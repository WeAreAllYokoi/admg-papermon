// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO.Compression;
using System.Text.Json;
using ADMG101.ModApi;
using ADMG101.ModApi.Views;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>
/// The one-time setup: reads the maps from the player's own game and runs Papermon's builders on them, in LÖVE with no window. The
/// built maps stay in the mod's cache folder until the game or the mod changes.
/// <para>
/// The launcher runs it before the game opens. When the game is started another way, the mod starts it itself
/// (<see cref="StartIfNeeded"/>) and the game stays in 2D until it's done.
/// </para>
/// </summary>
internal sealed class FieldPreparation(Mod mod, ExpansionGame game) : IViewPreparation
{
    public const string IndexFile = "index.json", InputFile = "input.zip";
    private const string Kit = "builder-kit.zip", WorkFolder = "building", DoneFile = "built.json";

    // How much of the setup is reading the game, against building the maps
    private const double GameRead = 0.1;

    // What one builder gets of the PC's free memory, for the largest maps, and what's left alone for everything else the PC runs
    private const long BuilderMemory = 3L << 30, Spare = 4L << 30;
    private static readonly Region[] Regions = [Region.Kanto, Region.Hoenn];

    private Task _beside = Task.CompletedTask;

    /// <summary>Raised on a thread of its own when a region's maps are ready, with that region.</summary>
    public event Action<Region>? Ready;

    public static string FolderOf(string cache, Region region) => Path.Combine(cache, region.Id);

    private sealed record Built(string Game, string Mod);

    private Built Wanted => new(game.Identity.GameId, mod.Manifest.Version.ToString());

    public bool IsBuilt(string cache, Region region)
    {
        try
        {
            string file = Path.Combine(FolderOf(cache, region), DoneFile);
            return File.Exists(file) && JsonSerializer.Deserialize<Built>(File.ReadAllText(file)) == Wanted;
        }
        catch (Exception error) when (error is IOException or JsonException or UnauthorizedAccessException)
        {
            return false;
        }
    }

    /// <summary>Builds what's missing beside the running game. Call it on the game's thread, which only reads the maps.</summary>
    public void StartIfNeeded(CancellationToken cancellation)
    {
        var missing = Regions.Where(r => !IsBuilt(mod.CacheFolder, r) || !IsOffered(r)).ToArray();
        if (missing.Length == 0)
        {
            return;
        }

        try
        {
            var clock = Stopwatch.StartNew();
            var work = Read(mod.CacheFolder, missing);
            mod.Log.Info($"The maps of {string.Join(" and ", missing.Select(r => r.Id))} are read ({clock.ElapsedMilliseconds} ms) and are being built.");
            _beside = Task.Run(() => BuildBesideGameAsync(work, cancellation), CancellationToken.None);
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            // A full disk, or a folder that something else has open, only costs the 3D
            mod.Log.Error($"The 3D maps can't be built now, so the game stays in 2D: {error.Message}");
        }
    }

    /// <summary>Gives a build beside the game, once it's cancelled, a moment to end its builders and remove what they made.</summary>
    public void WaitForEnd() => _beside.Wait(TimeSpan.FromSeconds(2));

    // Whether a built region could be shown. One that can't be read is built again.
    private bool IsOffered(Region region)
    {
        try
        {
            Ready?.Invoke(region);
            return true;
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            mod.Log.Warn($"The built maps of {region.Id} can't be read, so they're built again: {error.Message}");
            return false;
        }
    }

    private async Task BuildBesideGameAsync(List<(Region Region, GameExport Export)> work, CancellationToken cancellation)
    {
        try
        {
            await BuildAsync(mod.CacheFolder, work, new Progress<double>(), cancellation).ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (cancellation.IsCancellationRequested)
        {
            // The game closed. The next one starts the setup again.
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            mod.Log.Error($"The 3D maps couldn't be built, so the game stays in 2D: {error.Message}");
        }
    }

    public Task PrepareAsync(ViewPreparationContext context, IProgress<double> progress, CancellationToken cancellation)
    {
        // The game is read before anything is awaited, so that this stays on the thread the host called it on
        var missing = Regions.Where(r => !IsBuilt(context.CacheFolder, r)).ToArray();
        return BuildAsync(context.CacheFolder, Read(context.CacheFolder, missing), progress, cancellation);
    }

    private List<(Region Region, GameExport Export)> Read(string cache, Region[] regions)
    {
        string work = Path.Combine(cache, WorkFolder);
        Remove(work);
        var read = new List<(Region, GameExport)>();
        foreach (var region in regions)
        {
            var export = new GameExport(game, region);
            export.Write(Path.Combine(work, "input-" + region.Id));
            read.Add((region, export));
            foreach (string map in export.Limited)
            {
                mod.Log.Info($"{map} can change in more ways than the setup builds. The others are built when they're first seen.");
            }

            mod.Log.Info($"The game can change the blocks of {export.Versions.Count(v => v.Value.Count > 0)} maps of {region.Id}, which takes {export.Versions.Sum(v => v.Value.Count)} more builds.");
        }

        return read;
    }

    private async Task BuildAsync(string cache, List<(Region Region, GameExport Export)> regions, IProgress<double> progress, CancellationToken cancellation)
    {
        string work = Path.Combine(cache, WorkFolder);
        progress.Report(GameRead);
        try
        {
            string love = await UnpackKitAsync(mod, work, cancellation).ConfigureAwait(false);
            int total = regions.Sum(r => r.Export.Index.Count + r.Export.Versions.Sum(v => v.Value.Count)), built = 0;
            foreach (var (region, export) in regions)
            {
                string folder = FolderOf(cache, region);
                Remove(folder);
                Directory.CreateDirectory(Path.Combine(folder, "models"));
                Directory.CreateDirectory(Path.Combine(folder, "objects"));
                int flat = await RunBuildersAsync(love, work, region, export, () => progress.Report(GameRead + (0.98 - GameRead) * Interlocked.Increment(ref built) / total), cancellation).ConfigureAwait(false);
                KeepInput(Path.Combine(work, "input-" + region.Id), folder);
                KeepAtlases(Path.Combine(work, "input-" + region.Id, "atlas"), folder);
                File.Copy(Path.Combine(work, "input-" + region.Id, ObjectPictures.FlatFile), Path.Combine(folder, ObjectPictures.FlatFile));
                await File.WriteAllTextAsync(Path.Combine(folder, IndexFile), JsonSerializer.Serialize(export.Index), cancellation).ConfigureAwait(false);

                // Written last, so a setup that was stopped is done again
                await File.WriteAllTextAsync(Path.Combine(folder, DoneFile), JsonSerializer.Serialize(Wanted), cancellation).ConfigureAwait(false);
                mod.Log.Info($"{export.Index.Count - flat} maps of {region.Id} are built.");
                Ready?.Invoke(region);
            }

            progress.Report(1);
        }
        finally
        {
            TryRemove(work);
        }
    }

    // What building one of the maps again takes, for changes that no setup can know. Its tilesets' pictures are kept as they're shown.
    private static void KeepInput(string from, string to)
    {
        using var input = ZipFile.Open(Path.Combine(to, InputFile), ZipArchiveMode.Create);
        input.CreateEntryFromFile(Path.Combine(from, "maps.lua"), "maps.lua");
        foreach (string blocks in Directory.EnumerateFiles(Path.Combine(from, "atlas"), "*.lua"))
        {
            input.CreateEntryFromFile(blocks, "atlas/" + Path.GetFileName(blocks));
        }
    }

    /// <summary>Unpacks the builders and LÖVE, and returns LÖVE's program.</summary>
    public static async Task<string> UnpackKitAsync(Mod mod, string work, CancellationToken cancellation)
    {
        using (var kit = new ZipArchive(new MemoryStream(mod.ReadFile(Kit))))
        {
            kit.ExtractToDirectory(work, overwriteFiles: true);
        }

        return OperatingSystem.IsWindows() ? Path.Combine(work, "lovec", "lovec.exe") : await UnpackLinuxLoveAsync(work, cancellation).ConfigureAwait(false);
    }

    private static void KeepAtlases(string from, string to)
    {
        foreach (string under in Directory.EnumerateFiles(from, "*.under"))
        {
            using var file = new ZLibStream(File.Create(Path.Combine(to, Path.GetFileNameWithoutExtension(under) + ".tiles")), CompressionLevel.Optimal);
            file.Write(File.ReadAllBytes(under));
            file.Write(File.ReadAllBytes(Path.ChangeExtension(under, ".over")));
            file.Write(File.ReadAllBytes(Path.ChangeExtension(under, ".live")));
        }
    }

    // LÖVE's Lua opens files by the PC's own code page, so a player whose user name has other letters needs it to run from the
    // work folder, with every path given from there. Returns how many maps couldn't be built.
    private async Task<int> RunBuildersAsync(string love, string work, Region region, GameExport export, Action onMap, CancellationToken cancellation)
    {
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(cancellation);
        int builders = BuildersNow();
        var failed = new ConcurrentQueue<string>();
        var cuts = new ConcurrentQueue<Task>();
        using var cutting = new SemaphoreSlim(1);
        string folder = Path.Combine(work, "..", region.Id);
        var parts = Enumerable.Range(1, builders).Select(part => RunBuilderAsync(love, work, region, [$"{part}", $"{builders}"], onMap, OnBuilt, failed, stop.Token)).ToArray();
        var flat = new ConcurrentQueue<string>();
        try
        {
            // One that fails stops the others
            await foreach (var done in Task.WhenEach(parts).ConfigureAwait(false))
            {
                await done.ConfigureAwait(false);
            }

            // Several builders at once can run a PC out of memory. What failed is built again by one alone.
            foreach (string line in failed)
            {
                string map = line.Split(':')[0];
                mod.Log.Info($"One map is built again, because it failed the first time: {line}");
                await RunBuilderAsync(love, work, region, ["2", "2", map], () => { }, OnBuilt, flat, cancellation).ConfigureAwait(false);
            }

            await Task.WhenAll(cuts).ConfigureAwait(false);
        }
        catch
        {
            await stop.CancelAsync().ConfigureAwait(false);
            await Task.WhenAll(parts).ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing);
            await Task.WhenAll(cuts).ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing);
            throw;
        }

        foreach (string line in flat)
        {
            // The others don't depend on it
            mod.Log.Warn($"One map couldn't be built and stays in 2D: {line}");
            foreach (string left in Directory.EnumerateFiles(folder, line.Split(':')[0] + "~*.field"))
            {
                File.Delete(left);
            }
        }

        return flat.Count;

        void OnBuilt(string map) => cuts.Enqueue(Task.Run(async () =>
        {
            await cutting.WaitAsync(stop.Token).ConfigureAwait(false);
            try
            {
                CutPieces(folder, map, export);
            }
            finally
            {
                cutting.Release();
            }
        }, stop.Token));
    }

    // Keeps the cells around the changes of a map's versions, and lets go of the rest
    private static void CutPieces(string folder, string map, GameExport export)
    {
        var entry = export.Index.Values.First(e => e.File == map);
        string own = Path.Combine(folder, map);
        if (entry.Pieces.Square is { } square)
        {
            FieldPieces.Cut(new BlockFile(own + ".field"), [Square], closed: true).Write(Path.Combine(folder, square + ".field"));
        }

        foreach (var (n, version) in export.Versions[map].Index())
        {
            string file = $"{own}~{n + 1}.field";
            if (!File.Exists(file))
            {
                // The builder couldn't make this one
                continue;
            }

            var built = new BlockFile(file);
            File.Delete(file);
            if (version.Layer >= 0)
            {
                int width = Field.MetaOf(built).Width;
                CellRect[] cells = [.. version.Changed.Keys.Select(i => new CellRect(i % width, i / width, i % width + 1, i / width + 1))];
                FieldPieces.Cut(built, cells).Write($"{own}~layer{version.Layer}.field");
                continue;
            }

            foreach (var cluster in version.Clusters)
            {
                bool closed = entry.Pieces.Square is not null;
                FieldPieces.Cut(built, [cluster.Cells], closed).Write(Path.Combine(folder, closed ? cluster.Key + ".field" : $"{map}~{cluster.Key}.field"));
            }
        }
    }

    /// <summary>The part of the Battle Pyramid's floor that one map makes.</summary>
    public static readonly CellRect Square = new(0, 0, 8, 8);

    // Builders at once: a quarter of the PC, since the player may be doing something else with it, and no more than its free memory is enough for
    private static int BuildersNow()
    {
        return (int)Math.Clamp(Math.Min(Environment.ProcessorCount / 4, (FreeMemory.Read() - Spare) / BuilderMemory), 1, 4);
    }

    private async Task RunBuilderAsync(string love, string work, Region region, string[] share, Action onMap, Action<string> onBuilt, ConcurrentQueue<string> failed,
        CancellationToken cancellation)
    {
        // A builder ends after a big map, for its memory, and says where the next one goes on
        string? next = null;
        do
        {
            next = await RunBuilderOnceAsync(love, work, region, next is null ? share : [.. share, next], onMap, onBuilt, failed, cancellation).ConfigureAwait(false);
        }
        while (next is not null);
    }

    private async Task<string?> RunBuilderOnceAsync(string love, string work, Region region, string[] share, Action onMap, Action<string> onBuilt,
        ConcurrentQueue<string> failed, CancellationToken cancellation)
    {
        string[] arguments = ["builder", "papermon", "input-" + region.Id, "../" + region.Id, region.Root, region.Id, .. share];
        string last = "";
        string? next = null;
        int code = await RunAsync(love, work, arguments, line =>
        {
            if (line.StartsWith("built ", StringComparison.Ordinal))
            {
                onMap();
                onBuilt(line[6..].Trim());
            }
            else if (line.StartsWith("version ", StringComparison.Ordinal))
            {
                onMap();
            }
            else if (line.StartsWith("lost ", StringComparison.Ordinal))
            {
                mod.Log.Warn($"One change of a map couldn't be built and stays flat: {line[5..]}");
            }
            else if (line.StartsWith("failed ", StringComparison.Ordinal))
            {
                failed.Enqueue(line[7..]);
                onMap();
            }
            else if (line.StartsWith("next ", StringComparison.Ordinal))
            {
                next = line[5..].Trim();
            }
            else if (line.StartsWith("flat ", StringComparison.Ordinal))
            {
                mod.Log.Warn($"One object has no 3D shape and stays flat: {line[5..]}");
            }
            else
            {
                last = line;
            }
        }, cancellation).ConfigureAwait(false);
        if (code != 0)
        {
            throw new InvalidOperationException($"the map builder stopped with exit code {code}: {last}");
        }

        return next;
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

    public static void Remove(string folder)
    {
        if (Directory.Exists(folder))
        {
            Directory.Delete(folder, recursive: true);
        }
    }

    // A folder that can't be removed now is removed by the next setup
    private void TryRemove(string folder)
    {
        try
        {
            Remove(folder);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            mod.Log.Warn($"{folder} couldn't be removed: {error.Message}");
        }
    }
}
