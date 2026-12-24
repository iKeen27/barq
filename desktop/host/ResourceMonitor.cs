using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;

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
        using var gpu = new GpuQuery();
        var first = Network();
        var start = CpuTimes();
        var timer = Stopwatch.StartNew();
        await Task.Delay(650).ConfigureAwait(false);
        var end = CpuTimes();
        double seconds = timer.Elapsed.TotalSeconds;
        double? cpu = null;
        if (start is { } a && end is { } b && b.Total > a.Total && b.Idle >= a.Idle && b.Idle-a.Idle <= b.Total-a.Total)
            cpu = 100 * (1 - (double)(b.Idle-a.Idle)/(b.Total-a.Total));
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
        return new { cpu, ram, gpu = gpu.Read(), down, up, free = disk?.Free, capacity = disk?.Size };
    }

    private sealed class GpuQuery : IDisposable
    {
        private nint query, counter;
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

        public GpuQuery()
        {
            try
            {
                if (PdhOpenQueryW(null, 0, out query) == 0 &&
                    PdhAddEnglishCounterW(query, @"\GPU Engine(*)\Utilization Percentage", 0, out var handle) == 0 &&
                    PdhCollectQueryData(query) == 0) counter = handle;
            }
            catch (Exception ex) when (ex is DllNotFoundException or EntryPointNotFoundException) { }
        }

        public double? Read()
        {
            if (counter == 0 || PdhCollectQueryData(query) != 0) return null;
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
