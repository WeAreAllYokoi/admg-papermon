// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Diagnostics;
using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>
/// Ends the map builders with the game, however the game ends: Windows closes this job's last handle with the process, and then ends
/// every program in it. On Linux a builder goes on until its share of the maps is done.
/// </summary>
internal static class ProgramJob
{
    private const int ExtendedLimits = 9;
    private const uint EndWithJob = 0x2000;
    private static readonly Lazy<nint> Job = new(Create);

    /// <summary>
    /// Puts a program that was just started into the job, with whatever it starts. Where that can't be done the program runs all the
    /// same, and only a game that crashes leaves it behind.
    /// </summary>
    public static void Add(Process program)
    {
        if (OperatingSystem.IsWindows() && Job.Value != 0)
        {
            AssignProcessToJobObject(Job.Value, program.Handle);
        }
    }

    private static nint Create()
    {
        nint job = CreateJobObjectW(0, null);
        var limits = new Limits { Flags = EndWithJob };
        return job != 0 && SetInformationJobObject(job, ExtendedLimits, ref limits, Marshal.SizeOf<Limits>()) ? job : 0;
    }

    // JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    [StructLayout(LayoutKind.Sequential)]
    private struct Limits
    {
        public long ProcessTime, JobTime;
        public uint Flags;
        public nuint LeastWorkingSet, MostWorkingSet;
        public uint ActiveProcesses;
        public nuint Affinity;
        public uint PriorityClass, SchedulingClass;
        public ulong Reads, Writes, Others, BytesRead, BytesWritten, BytesOther;
        public nuint ProcessMemory, JobMemory, PeakProcessMemory, PeakJobMemory;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern nint CreateJobObjectW(nint attributes, string? name);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetInformationJobObject(nint job, int kind, ref Limits limits, int size);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool AssignProcessToJobObject(nint job, nint process);
}
