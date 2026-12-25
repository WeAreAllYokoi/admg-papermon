// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Diagnostics;
using System.IO.Compression;

namespace PapermonField;

/// <summary>Unpacks and runs the map builders.</summary>
internal static class Programs
{
    /// <summary>Unpacks the builders and LÖVE, and returns LÖVE's program.</summary>
    public static async Task<string> UnpackKitAsync(byte[] packed, string work, CancellationToken cancellation)
    {
        using (var kit = new ZipArchive(new MemoryStream(packed)))
        {
            kit.ExtractToDirectory(work, overwriteFiles: true);
        }

        return OperatingSystem.IsWindows() ? Path.Combine(work, "lovec", "lovec.exe") : await UnpackLinuxLoveAsync(work, cancellation).ConfigureAwait(false);
    }

    // The game, or whatever else the player runs, comes first
    private static void GiveWay(Process running)
    {
        try
        {
            running.PriorityClass = ProcessPriorityClass.BelowNormal;
        }
        catch (Exception error) when (error is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            // Linux refuses it to a program that gives way more than that already, and one that has ended has none
        }
    }

    /// <summary>Runs a program with no window, handing over each line it writes, and returns its exit code.</summary>
    public static async Task<int> RunAsync(string program, string work, string[] arguments, Action<string> onLine, CancellationToken cancellation)
    {
        var start = new ProcessStartInfo(program)
        {
            WorkingDirectory = work, UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
        };
        foreach (string argument in arguments)
        {
            start.ArgumentList.Add(argument);
        }

        // Anything started from an AppImage inherits its APPDIR, and LÖVE's start script would look for LÖVE in there
        start.Environment.Remove("APPDIR");
        using var running = Process.Start(start) ?? throw new InvalidOperationException($"{Path.GetFileName(program)} didn't start");
        try
        {
            ProgramJob.Add(running);
            GiveWay(running);
            var errors = running.StandardError.ReadToEndAsync(cancellation);
            while (await running.StandardOutput.ReadLineAsync(cancellation).ConfigureAwait(false) is { } line)
            {
                onLine(line);
            }

            await running.WaitForExitAsync(cancellation).ConfigureAwait(false);
            string error = (await errors.ConfigureAwait(false)).Trim();
            if (error.Length > 0)
            {
                onLine(error);
            }

            return running.ExitCode;
        }
        finally
        {
            if (!running.HasExited)
            {
                running.Kill(entireProcessTree: true);
                await running.WaitForExitAsync(CancellationToken.None).ConfigureAwait(false);
            }
        }
    }

    // LÖVE's Linux version is one AppImage file. Run as it is, it needs FUSE 2, which newer Linux systems leave out, so it
    // unpacks itself first and its start script is run from the folder that makes.
    private static async Task<string> UnpackLinuxLoveAsync(string work, CancellationToken cancellation)
    {
        string file = Path.Combine(work, "love-linux", "love-11.5-x86_64.AppImage");
        if (!OperatingSystem.IsWindows())
        {
            File.SetUnixFileMode(file, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        }

        int code = await RunAsync(file, work, ["--appimage-extract"], _ => { }, cancellation).ConfigureAwait(false);
        return code == 0 ? Path.Combine(work, "squashfs-root", "AppRun") : throw new InvalidOperationException($"LÖVE couldn't be unpacked (exit code {code})");
    }
}
