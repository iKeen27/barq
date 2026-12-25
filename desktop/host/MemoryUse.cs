using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Barq;

// Shows which programs hold memory and asks one to close the same way its X button does.
// It never empties working sets or the standby list. That raises the free number and makes programs reload from disk.
internal static class MemoryUse
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Totals { public uint Size, Load; public ulong Physical, Available, Page, AvailablePage, Virtual, AvailableVirtual, Extended; }
    [StructLayout(LayoutKind.Sequential)]
    private struct Counters
    {
        public uint Size, Faults;
        public nuint PeakWorkingSet, WorkingSet, PeakPagedPool, PagedPool, PeakNonPagedPool, NonPagedPool, Pagefile, PeakPagefile, Private;
        public nuint PrivateWorkingSet;
        public ulong SharedCommit;
    }
    [DllImport("kernel32.dll")] private static extern bool GlobalMemoryStatusEx(ref Totals totals);
    [DllImport("kernel32.dll")] private static extern nint OpenProcess(uint access, bool inherit, int id);
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(nint handle);
    [DllImport("kernel32.dll", EntryPoint = "K32GetProcessMemoryInfo")] private static extern bool GetMemory(nint process, ref Counters counters, uint size);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, EntryPoint = "QueryFullProcessImageNameW")] private static extern bool GetImage(nint process, uint flags, [Out] char[] name, ref uint size);

    private sealed record Group(string Path, string Name, List<int> Ids, ulong Bytes, bool Windowed, bool System);

    private static (string? Path, ulong Bytes) Look(int id)
    {
        var handle = OpenProcess(0x1000, false, id);
        if (handle == 0) return (null, 0);
        try
        {
            var counters = new Counters { Size = (uint)Marshal.SizeOf<Counters>() };
            ulong bytes = 0;
            // The private working set is the "Memory" column in Task Manager. Older Windows does not know the longer form.
            if (GetMemory(handle, ref counters, counters.Size)) bytes = counters.PrivateWorkingSet;
            else
            {
                var size = (uint)Marshal.OffsetOf<Counters>(nameof(Counters.PrivateWorkingSet));
                counters.Size = size;
                if (GetMemory(handle, ref counters, size)) bytes = Math.Min(counters.WorkingSet, counters.Private);
            }
            var name = new char[1024];
            var length = (uint)name.Length;
            return (GetImage(handle, 0, name, ref length) ? new string(name, 0, (int)length) : null, bytes);
        }
        finally { CloseHandle(handle); }
    }

    private static List<Group> Groups()
    {
        using var self = Process.GetCurrentProcess();
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows) + Path.DirectorySeparatorChar;
        var found = new Dictionary<string, Group>(StringComparer.OrdinalIgnoreCase);
        foreach (var process in Process.GetProcesses())
            using (process)
            {
                try
                {
                    if (process.SessionId != self.SessionId) continue;
                    var (path, bytes) = Look(process.Id);
                    if (path == null || bytes == 0) continue;
                    var windowed = process.MainWindowHandle != 0;
                    if (!found.TryGetValue(path, out var group))
                    {
                        string? title = null;
                        try { title = FileVersionInfo.GetVersionInfo(path).FileDescription?.Trim(); } catch (IOException) { }
                        group = new(path, string.IsNullOrEmpty(title) || title.Length > 60 ? Path.GetFileNameWithoutExtension(path) : title, [], 0, false,
                            path.StartsWith(windows, StringComparison.OrdinalIgnoreCase) || string.Equals(path, Environment.ProcessPath, StringComparison.OrdinalIgnoreCase) ||
                            Path.GetFileName(path).Equals("msedgewebview2.exe", StringComparison.OrdinalIgnoreCase));
                    }
                    group.Ids.Add(process.Id);
                    found[path] = group with { Bytes = group.Bytes + bytes, Windowed = group.Windowed || windowed };
                }
                catch (Exception error) when (error is InvalidOperationException or System.ComponentModel.Win32Exception) { }
            }
        return [.. found.Values.OrderByDescending(group => group.Bytes)];
    }

    private static string? Picture(string path)
    {
        try
        {
            using var icon = Icon.ExtractAssociatedIcon(path);
            using var bitmap = icon?.ToBitmap();
            using var stream = new MemoryStream();
            bitmap?.Save(stream, System.Drawing.Imaging.ImageFormat.Png);
            return stream.Length > 0 ? Convert.ToBase64String(stream.ToArray()) : null;
        }
        catch (Exception error) when (error is IOException or ArgumentException or ExternalException) { return null; }
    }

    internal static object Read()
    {
        var totals = new Totals { Size = (uint)Marshal.SizeOf<Totals>() };
        if (!GlobalMemoryStatusEx(ref totals)) throw new InvalidOperationException();
        return new
        {
            total = totals.Physical, available = totals.Available,
            items = Groups().Take(12).Select(group => new
                { path = group.Path, name = group.Name, bytes = group.Bytes, count = group.Ids.Count, closable = group.Windowed && !group.System, system = group.System, picture = Picture(group.Path) }).ToArray()
        };
    }

    internal static string Close(string? path)
    {
        // The list is read again, so only a program that is still listed and may be closed can be named here.
        var group = Groups().FirstOrDefault(item => item.Windowed && !item.System && string.Equals(item.Path, path, StringComparison.OrdinalIgnoreCase)) ?? throw new ArgumentException();
        var asked = false;
        foreach (var id in group.Ids)
            try { using var process = Process.GetProcessById(id); asked |= process.CloseMainWindow(); }
            catch (Exception error) when (error is ArgumentException or InvalidOperationException) { }
        for (var i = 0; asked && i < 16; i++)
        {
            Thread.Sleep(500);
            if (!Groups().Any(item => string.Equals(item.Path, group.Path, StringComparison.OrdinalIgnoreCase))) return "Closed";
        }
        // It may be asking to save, or it keeps running near the clock. Nothing is forced.
        return "StillOpen";
    }
}
