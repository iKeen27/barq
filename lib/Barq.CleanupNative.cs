using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace Barq
{
    public static class CleanupFile
    {
        private const uint ReadAttributes = 0x80;
        private const uint Delete = 0x10000;
        private const uint OpenExisting = 3;
        private const uint OpenReparsePoint = 0x00200000;
        private const uint ExcludedAttributes = 0x1 | 0x2 | 0x4 | 0x10 | 0x400 | 0x1000 | 0x40000 | 0x80000 | 0x100000 | 0x400000;

        [DllImport("shell32.dll")]
        private static extern int SHGetKnownFolderPath(ref Guid folder, uint flags, IntPtr token, out IntPtr path);

        public static string GetDownloadsPath()
        {
            var downloads = new Guid("374DE290-123F-4565-9164-39C4925E467B");
            const uint DoNotVerify = 0x4000;
            IntPtr path;
            int result = SHGetKnownFolderPath(ref downloads, DoNotVerify, IntPtr.Zero, out path);
            try
            {
                Marshal.ThrowExceptionForHR(result);
                return Marshal.PtrToStringUni(path);
            }
            finally { if (path != IntPtr.Zero) Marshal.FreeCoTaskMem(path); }
        }

        public static string ResolveFolderPath(string path)
        {
            const uint BackupSemantics = 0x02000000;
            using (var folder = CreateFile(path, ReadAttributes, 7, IntPtr.Zero, OpenExisting, BackupSemantics, IntPtr.Zero))
            {
                if (folder.IsInvalid) throw new Win32Exception();
                var final = new StringBuilder(32768);
                uint length = GetFinalPathNameByHandle(folder, final, (uint)final.Capacity, 0);
                if (length == 0 || length >= final.Capacity) throw new Win32Exception();
                var resolved = final.ToString();
                if (!resolved.StartsWith(@"\\?\", StringComparison.Ordinal) || resolved.StartsWith(@"\\?\UNC\", StringComparison.Ordinal))
                    throw new InvalidOperationException("Protected folder has no local canonical path");
                return resolved.Substring(4);
            }
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct FileInfo
        {
            public uint Attributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME Creation;
            public System.Runtime.InteropServices.ComTypes.FILETIME Access;
            public System.Runtime.InteropServices.ComTypes.FILETIME Write;
            public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFile(string name, uint access, uint share,
            IntPtr security, uint disposition, uint flags, IntPtr template);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle handle, out FileInfo info);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern uint GetFinalPathNameByHandle(SafeFileHandle handle, StringBuilder path, uint size, uint flags);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool SetFileInformationByHandle(SafeFileHandle handle, int kind, ref byte deleteFile, uint size);

        public sealed class Snapshot
        {
            public string Identity { get; set; }
            public long Length { get; set; }
            public long CreationTicks { get; set; }
            public long WriteTicks { get; set; }
        }

        private static long Join(uint high, uint low) { return ((long)high << 32) | low; }

        private static long ToTicks(System.Runtime.InteropServices.ComTypes.FILETIME t)
        {
            return DateTime.FromFileTimeUtc(Join((uint)t.dwHighDateTime, (uint)t.dwLowDateTime)).Ticks;
        }

        private static Snapshot Read(SafeFileHandle handle, string path)
        {
            FileInfo info;
            if (!GetFileInformationByHandle(handle, out info)) throw new Win32Exception();
            if ((info.Attributes & ExcludedAttributes) != 0 || info.Links != 1)
                throw new InvalidOperationException("ExcludedFile");
            var final = new StringBuilder(32768);
            uint length = GetFinalPathNameByHandle(handle, final, (uint)final.Capacity, 0);
            if (length == 0 || length >= final.Capacity) throw new Win32Exception();
            if (!String.Equals(final.ToString(), @"\\?\" + path, StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException("ResolvedPathChanged");
            return new Snapshot {
                Identity = String.Format("{0:X8}:{1:X8}{2:X8}", info.Volume, info.IndexHigh, info.IndexLow),
                Length = Join(info.SizeHigh, info.SizeLow),
                CreationTicks = ToTicks(info.Creation),
                WriteTicks = ToTicks(info.Write)
            };
        }

        public static Snapshot Inspect(string path)
        {
            using (var handle = CreateFile(path, ReadAttributes, 7, IntPtr.Zero, OpenExisting, OpenReparsePoint, IntPtr.Zero))
            {
                if (handle.IsInvalid) throw new Win32Exception();
                return Read(handle, path);
            }
        }

        public static void RemoveVerified(string path, string identity, long length, long created, long written, long cutoff)
        {
            // Exclusive access rejects open files. Mark this same handle only after validating
            // all file identity and metadata, and its normalized local path.
            using (var handle = CreateFile(path, ReadAttributes | Delete, 0, IntPtr.Zero,
                OpenExisting, OpenReparsePoint, IntPtr.Zero))
            {
                if (handle.IsInvalid) throw new Win32Exception();
                var current = Read(handle, path);
                if (current.Identity != identity || current.Length != length || current.CreationTicks != created ||
                    current.WriteTicks != written || current.CreationTicks >= cutoff || current.WriteTicks >= cutoff)
                    throw new InvalidOperationException("ChangedSincePreview");
                byte deleteFile = 1;
                if (!SetFileInformationByHandle(handle, 4, ref deleteFile, 1)) throw new Win32Exception();
            }
        }
    }
}
