// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>How much memory the PC has left for new programs.</summary>
internal static class FreeMemory
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Status
    {
        public uint Length, Load;
        public ulong Total, Free, MostPromised, LeftToPromise, TotalVirtual, FreeVirtual, FreeExtended;
    }

    [DllImport("kernel32.dll", EntryPoint = "GlobalMemoryStatusEx")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetStatus(ref Status status);

    /// <summary>
    /// The bytes that are free. Windows promises programs memory before they use it, and refuses every program when it can promise no
    /// more, so the smaller of the two counts there.
    /// </summary>
    public static long Read()
    {
        if (OperatingSystem.IsWindows())
        {
            var status = new Status { Length = (uint)Marshal.SizeOf<Status>() };
            return GetStatus(ref status) ? (long)Math.Min(status.Free, status.LeftToPromise) : 0;
        }

        // In kilobytes
        const string Name = "MemAvailable:";
        string? line = File.Exists("/proc/meminfo") ? File.ReadLines("/proc/meminfo").FirstOrDefault(l => l.StartsWith(Name, StringComparison.Ordinal)) : null;
        return line is not null && long.TryParse(line[Name.Length..].Replace("kB", "", StringComparison.Ordinal), NumberStyles.AllowLeadingWhite | NumberStyles.AllowTrailingWhite,
            CultureInfo.InvariantCulture, out long kilobytes) ? kilobytes << 10 : 0;
    }
}
