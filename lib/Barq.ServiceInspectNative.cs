using System;
using System.Runtime.InteropServices;

namespace Barq
{
    public static class ServiceInspect
    {
        private const uint ManagerConnect = 1;
        private const uint QueryConfig = 1;
        private const uint DelayedAutoStartInfo = 3;
        private const uint TriggerInfoLevel = 8;
        private const int ServiceDoesNotExist = 1060;
        private const int InsufficientBuffer = 122;

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr OpenSCManager(string machine, string database, uint access);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr OpenService(IntPtr manager, string name, uint access);
        [DllImport("advapi32.dll")]
        private static extern bool CloseServiceHandle(IntPtr handle);
        [DllImport("advapi32.dll", EntryPoint = "QueryServiceConfig2W", SetLastError = true)]
        private static extern bool QueryServiceConfig2(IntPtr service, uint level, IntPtr buffer, uint size, out uint needed);

        [StructLayout(LayoutKind.Sequential)]
        private struct TriggerInfo
        {
            public uint Count;
            public IntPtr Triggers, Reserved;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct Trigger
        {
            public uint Type, Action;
            public IntPtr Subtype;
            public uint ItemCount;
            public IntPtr Items;
        }

        public sealed class Configuration
        {
            public bool Present { get; set; }
            public bool Missing { get; set; }
            public bool? Delayed { get; set; }
            public int? StartTriggers { get; set; }
            public int? StopTriggers { get; set; }
        }

        public static Configuration ReadConfiguration(string name)
        {
            var result = new Configuration();
            IntPtr manager = OpenSCManager(null, null, ManagerConnect);
            if (manager == IntPtr.Zero) return result;
            try
            {
                IntPtr service = OpenService(manager, name, QueryConfig);
                if (service == IntPtr.Zero)
                {
                    result.Missing = Marshal.GetLastWin32Error() == ServiceDoesNotExist;
                    return result;
                }
                try
                {
                    result.Present = true;
                    IntPtr delayed = Marshal.AllocHGlobal(sizeof(int));
                    try
                    {
                        uint needed;
                        if (QueryServiceConfig2(service, DelayedAutoStartInfo, delayed, sizeof(int), out needed))
                            result.Delayed = Marshal.ReadInt32(delayed) != 0;
                    }
                    finally { Marshal.FreeHGlobal(delayed); }
                    ReadTriggers(service, result);
                }
                finally { CloseServiceHandle(service); }
            }
            finally { CloseServiceHandle(manager); }
            return result;
        }

        private static void ReadTriggers(IntPtr service, Configuration result)
        {
            uint size;
            if (QueryServiceConfig2(service, TriggerInfoLevel, IntPtr.Zero, 0, out size) ||
                Marshal.GetLastWin32Error() != InsufficientBuffer || size < Marshal.SizeOf(typeof(TriggerInfo)) || size > 65536) return;
            IntPtr buffer = Marshal.AllocHGlobal((int)size);
            try
            {
                uint needed;
                if (!QueryServiceConfig2(service, TriggerInfoLevel, buffer, size, out needed)) return;
                var info = (TriggerInfo)Marshal.PtrToStructure(buffer, typeof(TriggerInfo));
                int stride = Marshal.SizeOf(typeof(Trigger));
                long offset = info.Triggers.ToInt64() - buffer.ToInt64();
                if (info.Count != 0 &&
                    (offset < 0 || offset > size || (long)info.Count * stride > size - offset)) return;
                int starts = 0, stops = 0;
                for (int i = 0; i < info.Count; i++)
                {
                    var trigger = (Trigger)Marshal.PtrToStructure(IntPtr.Add(info.Triggers, i * stride), typeof(Trigger));
                    if (trigger.Action == 1) starts++;
                    else if (trigger.Action == 2) stops++;
                    else return;
                }
                result.StartTriggers = starts;
                result.StopTriggers = stops;
            }
            finally { Marshal.FreeHGlobal(buffer); }
        }
    }
}
