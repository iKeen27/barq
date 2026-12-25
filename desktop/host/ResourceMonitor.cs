using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Barq;

// One bounded sample per request. No background timer, files, elevation or per-process data sent to the UI.
internal sealed class ResourceMonitor
{
    private Task<object>? pending;

    // Called on the WebView dispatcher. Share an outstanding read across rapid tab changes.
    public Task<object> SampleAsync() => pending is { IsCompleted: false } ? pending : pending = Task.Run(MeasureAsync);

    [DllImport("kernel32.dll")]
    private static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    [DllImport("kernel32.dll")]
    private static extern bool GlobalMemoryStatusEx(ref MemoryInfo memory);
    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryInfo
    {
        public uint Size, Load;
        public ulong Physical, Available, Page, AvailablePage, Virtual, AvailableVirtual, Extended;
    }

    [DllImport("kernel32.dll")]
    private static extern ushort GetActiveProcessorGroupCount();

    private static (long Idle, long Total)? CpuTimes() =>
        GetActiveProcessorGroupCount() == 1 && GetSystemTimes(out var idle, out var kernel, out var user) ? (idle, kernel + user) : null;

    private static (long Free, long Size)? Volume()
    {
        try
        {
            var drive = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)!);
            return (drive.TotalFreeSpace, drive.TotalSize);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { return null; }
    }

    private static Dictionary<string,(long Rx,long Tx)> Network()
    {
        var values = new Dictionary<string,(long,long)>();
        try
        {
            foreach (var nic in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (nic.OperationalStatus != OperationalStatus.Up ||
                    nic.NetworkInterfaceType is NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel) continue;
                try
                {
                    var stats = nic.GetIPStatistics();
                    values[nic.Id] = (stats.BytesReceived, stats.BytesSent);
                }
                catch (NetworkInformationException) { }
            }
        }
        catch (NetworkInformationException) { }
        return values;
    }

    private static async Task<object> MeasureAsync()
    {
        using var counters = new CounterQuery();
        var first = Network();
        var start = CpuTimes();
        var timer = Stopwatch.StartNew();
        await Task.Delay(650).ConfigureAwait(false);
        var end = CpuTimes();
        double seconds = timer.Elapsed.TotalSeconds;
        double? cpu = null;
        if (start is { } a && end is { } b && b.Total > a.Total && b.Idle >= a.Idle && b.Idle-a.Idle <= b.Total-a.Total)
            cpu = 100 * (1 - (double)(b.Idle-a.Idle)/(b.Total-a.Total));
        counters.Collect();
        if (BoostedCpu && counters.Cpu() is { } utility) cpu = utility;
        double? down = null, up = null;
        foreach (var (key, last) in Network())
        {
            if (!first.TryGetValue(key,out var old) || last.Rx < old.Rx || last.Tx < old.Tx) continue;
            down = (down ?? 0) + (last.Rx-old.Rx)*8d/seconds/1e6;
            up = (up ?? 0) + (last.Tx-old.Tx)*8d/seconds/1e6;
        }
        var mem = new MemoryInfo { Size = (uint)Marshal.SizeOf<MemoryInfo>() };
        double? ram = GlobalMemoryStatusEx(ref mem) && mem.Physical > 0 && mem.Available <= mem.Physical
            ? 100d*(mem.Physical-mem.Available)/mem.Physical : null;
        var disk = Volume();
        var card = NvidiaDriver.Read();
        return new { cpu, ram, gpu = card ?? counters.Gpu(), gpuSource = card == null ? "windows" : "nvidia", down, up, free = disk?.Free, capacity = disk?.Size };
    }

    // Task Manager multiplied the busy time by the clock speed until Windows 11 24H2 revision 4061, then switched to
    // plain busy time. Follow the installed version, so both windows show the same number.
    private static readonly bool BoostedCpu = Environment.OSVersion.Version.Build is var build &&
        (build < 26100 || build == 26100 && Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "UBR", null) is int revision && revision < 4061);

    // The Windows counter includes time a program only waits on the card. With OBS open it can say 88% while the card
    // itself is 10% busy. The NVIDIA driver reports the card's own figure, so it comes first.
    private static class NvidiaDriver
    {
        [StructLayout(LayoutKind.Sequential)] private struct Rates { public uint Gpu, Memory; }
        private delegate int Start();
        private delegate int Count(out uint count);
        private delegate int Handle(uint index, out nint device);
        private delegate int Utilization(nint device, out Rates rates);
        private static readonly nint library = Load();
        private static readonly nint[] devices = Open();

        private static nint Load() =>
            NativeLibrary.TryLoad(Path.Combine(Environment.SystemDirectory, "nvml.dll"), out var handle) ? handle : 0;
        private static T? Entry<T>(string name) where T : Delegate =>
            library != 0 && NativeLibrary.TryGetExport(library, name, out var address) ? Marshal.GetDelegateForFunctionPointer<T>(address) : null;
        private static readonly Utilization? read = Entry<Utilization>("nvmlDeviceGetUtilizationRates");

        private static nint[] Open()
        {
            if (Entry<Start>("nvmlInit_v2") is not { } start || start() != 0 ||
                Entry<Count>("nvmlDeviceGetCount_v2") is not { } count || count(out var total) != 0 ||
                Entry<Handle>("nvmlDeviceGetHandleByIndex_v2") is not { } open) return [];
            var found = new List<nint>();
            for (uint i = 0; i < Math.Min(total, 8); i++) if (open(i, out var device) == 0) found.Add(device);
            return [.. found];
        }

        public static double? Read()
        {
            double? busiest = null;
            foreach (var device in devices)
                if (read != null && read(device, out var rates) == 0 && rates.Gpu <= 100) busiest = Math.Max(busiest ?? 0, rates.Gpu);
            return busiest;
        }
    }

    private sealed class CounterQuery : IDisposable
    {
        private readonly nint query, counter, utility;
        private bool collected;
        [StructLayout(LayoutKind.Sequential)]
        private struct Single { public uint Status; public double Value; }
        [DllImport("pdh.dll")] private static extern uint PdhGetFormattedCounterValue(nint counter, uint format, nint type, out Single value);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern uint PdhOpenQueryW(string? source, nuint user, out nint query);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern uint PdhAddEnglishCounterW(nint query, string path, nuint user, out nint counter);
        [DllImport("pdh.dll")] private static extern uint PdhCollectQueryData(nint query);
        [DllImport("pdh.dll")] private static extern uint PdhCloseQuery(nint query);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern uint PdhGetFormattedCounterArrayW(nint counter, uint format, ref uint size, out uint count, nint buffer);
        [StructLayout(LayoutKind.Sequential)]
        private struct Item { public nint Name; public uint Status; public double Value; }

        public CounterQuery()
        {
            try
            {
                if (PdhOpenQueryW(null, 0, out query) != 0) return;
                if (PdhAddEnglishCounterW(query, @"\GPU Engine(*)\Utilization Percentage", 0, out var gpu) == 0) counter = gpu;
                if (PdhAddEnglishCounterW(query, @"\Processor Information(_Total)\% Processor Utility", 0, out var cpu) == 0) utility = cpu;
                PdhCollectQueryData(query);
            }
            catch (Exception ex) when (ex is DllNotFoundException or EntryPointNotFoundException) { }
        }

        public void Collect() => collected = query != 0 && PdhCollectQueryData(query) == 0;

        public double? Cpu() => collected && utility != 0 && PdhGetFormattedCounterValue(utility, 0x200, 0, out var value) == 0 &&
            value.Status <= 1 && double.IsFinite(value.Value) && value.Value >= 0 ? Math.Min(100, value.Value) : null;

        public double? Gpu()
        {
            if (counter == 0 || !collected) return null;
            const uint format = 0x200, moreData = 0x800007D2;
            uint size = 0;
            if (PdhGetFormattedCounterArrayW(counter, format, ref size, out _, 0) != moreData || size is 0 or > 16777216) return null;
            var buffer = Marshal.AllocHGlobal((int)size);
            try
            {
                var stride = Marshal.SizeOf<Item>();
                if (PdhGetFormattedCounterArrayW(counter, format, ref size, out var count, buffer) != 0 || count > size / stride) return null;
                var engines = new Dictionary<string,double>(StringComparer.OrdinalIgnoreCase);
                for (var i=0; i<count; i++)
                {
                    var item = Marshal.PtrToStructure<Item>(buffer + i*stride);
                    if (item.Status > 1 || !double.IsFinite(item.Value) || item.Value < 0) continue;
                    var name = Marshal.PtrToStringUni(item.Name) ?? "";
                    int start = name.IndexOf("luid_", StringComparison.OrdinalIgnoreCase);
                    int end = name.IndexOf("_engtype_", StringComparison.OrdinalIgnoreCase);
                    if (start < 0 || end <= start) continue;
                    var engine = name[start..end];
                    engines[engine] = engines.GetValueOrDefault(engine) + item.Value;
                }
                return engines.Count == 0 ? null : Math.Min(100, engines.Values.Max());
            }
            finally { Marshal.FreeHGlobal(buffer); }
        }

        public void Dispose() { if (query != 0) PdhCloseQuery(query); }
    }
}
