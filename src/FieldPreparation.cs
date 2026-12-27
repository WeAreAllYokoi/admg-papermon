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
/// built maps stay in the mod's cache folder until the game or the mod changes. Maps that another mod changes are built apart from them
/// (<see cref="ChangedMaps"/>).
/// <para>
/// The launcher runs it before the game opens. When the game is started another way, the mod starts it itself
/// (<see cref="StartIfNeeded"/>) and the game stays in 2D until it's done.
/// </para>
/// </summary>
internal sealed class FieldPreparation(Mod mod, ExpansionGame game, ChangedMaps changed) : IViewPreparation
{
    /// <summary>Another mod can change the maps.</summary>
    public bool DependsOnOtherMods => true;

    public const string IndexFile = "index.json", InputFile = "input.zip";
    public const string Kit = "builder-kit.zip";
    private const string WorkFolder = "building", DoneFile = "built.json";

    // How much of the setup is reading the game, against building the maps
    private const double GameRead = 0.1;

    // What one builder gets of the PC's free memory, for the largest maps, and what's left alone for everything else the PC runs
    private const long BuilderMemory = 3L << 30, Spare = 4L << 30;

    private Task _beside = Task.CompletedTask;
    private Region[]? _regions;

    /// <summary>Raised on a thread of its own when a region's maps are ready, with that region.</summary>
    public event Action<Region>? Ready;

    public static string FolderOf(string cache, Region region) => Path.Combine(cache, region.Id);

    private sealed record Built(string Game, string Mod);

    // Maps of one region to build, from an input folder to an output folder. `Changed` has the ones that mods changed, or is null for the region as the game has it.
    private sealed record Batch(Region Region, GameExport Export, string Input, string Output, ChangedMapFile[]? Changed)
    {
        public int Count => Changed is null ? Export.Index.Count + Export.Versions.Sum(v => v.Value.Count) : Changed.Sum(c => 1 + Export.Versions[Export.FileOf(c.Map)].Count);
    }

    // The regions this game has. Not every game has Johto.
    private Region[] Regions => _regions ??= [.. Region.All.Where(r => changed.ExportBefore(r).IsInGame)];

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
        try
        {
            var clock = Stopwatch.StartNew();
            Region[] missing = [.. Regions.Where(r => !IsBuilt(mod.CacheFolder, r) || !IsOffered(r))];
            var work = Read(mod.CacheFolder, missing);
            if (work.Count == 0)
            {
                return;
            }

            mod.Log.Info($"The maps of {string.Join(" and ", work.Select(b => b.Region.Id).Distinct())} are read ({clock.ElapsedMilliseconds} ms) and are being built.");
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

    private async Task BuildBesideGameAsync(List<Batch> work, CancellationToken cancellation)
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
        Region[] missing = [.. Regions.Where(r => !IsBuilt(context.CacheFolder, r))];
        return BuildAsync(context.CacheFolder, Read(context.CacheFolder, missing), progress, cancellation);
    }

    // What has to be built: these whole regions, and in each region the maps that mods changed and that aren't there yet
    private List<Batch> Read(string cache, Region[] regions)
    {
        string work = Path.Combine(cache, WorkFolder);
        Remove(work);
        var read = new List<Batch>();
        foreach (var region in regions)
        {
            var export = changed.ExportBefore(region);
            export.Write(Path.Combine(work, "input-" + region.Id));
            read.Add(new Batch(region, export, "input-" + region.Id, "../" + region.Id, null));
            foreach (string map in export.Limited)
            {
                mod.Log.Info($"{map} can change in more ways than the setup builds. The others are built when they're first seen.");
            }

            mod.Log.Info($"The game can change the blocks of {export.Versions.Count(v => v.Value.Count > 0)} maps of {region.Id}, which takes {export.Versions.Sum(v => v.Value.Count)} more builds.");
        }

        foreach (var region in Regions)
        {
            string folder = FolderOf(cache, region);
            bool isWhole = regions.Contains(region);
            var changes = changed.Of(region);
            if (changes.Maps.All(m => m.File is null) || (!isWhole && changed.AreBuilt(folder, region)))
            {
                continue;
            }

            // A region that's built again starts with an empty folder
            ChangedMapFile[] maps = isWhole ? [.. changes.Maps.Where(m => m.File is not null)] : changed.Missing(folder, region);
            string input = $"input-{region.Id}-{ChangedMaps.Folder}";
            changes.Export.Write(Path.Combine(work, input), maps.Select(m => m.Map.Id).ToHashSet(), changed.Before.ToDictionary(m => m.Id));
            read.Add(new Batch(region, changes.Export, input, $"output-{region.Id}", maps));
            mod.Log.Info($"Other mods change {changes.Maps.Count} maps of {region.Id}, or what shows beside them. {maps.Length} have to be built.");
        }

        return read;
    }

    private async Task BuildAsync(string cache, List<Batch> batches, IProgress<double> progress, CancellationToken cancellation)
    {
        string work = Path.Combine(cache, WorkFolder);
        if (batches.Count == 0)
        {
            progress.Report(1);
            return;
        }

        progress.Report(GameRead);
        try
        {
            string love = await Programs.UnpackKitAsync(mod.ReadFile(Kit), work, cancellation).ConfigureAwait(false);
            int total = Math.Max(1, batches.Sum(b => b.Count)), built = 0;
            foreach (var batch in batches)
            {
                var (region, export) = (batch.Region, batch.Export);
                string folder = FolderOf(cache, region), output = Path.GetFullPath(Path.Combine(work, batch.Output));
                Remove(output);
                Directory.CreateDirectory(Path.Combine(output, "models"));
                Directory.CreateDirectory(Path.Combine(output, "objects"));
                int flat = batch.Count == 0 ? 0 : await RunBuildersAsync(love, work, batch, output, () => progress.Report(GameRead + (0.98 - GameRead) * Interlocked.Increment(ref built) / total), cancellation).ConfigureAwait(false);
                KeepAtlases(Path.Combine(work, batch.Input, "atlas"), folder);
                if (batch.Changed is { } maps)
                {
                    changed.Keep(output, folder, region, maps);
                    KeepInput(Path.Combine(work, batch.Input), Path.Combine(folder, changed.Of(region).Input));
                    changed.Trim(folder, region);
                    mod.Log.Info($"{maps.Length - flat} changed maps of {region.Id} are built.");
                    Ready?.Invoke(region);
                    continue;
                }

                KeepInput(Path.Combine(work, batch.Input), Path.Combine(folder, InputFile));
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
    private static void KeepInput(string from, string to) => WriteWhole(to, part =>
    {
        File.Delete(part);
        using var input = ZipFile.Open(part, ZipArchiveMode.Create);
        input.CreateEntryFromFile(Path.Combine(from, "maps.lua"), "maps.lua");
        foreach (string blocks in Directory.EnumerateFiles(Path.Combine(from, "atlas"), "*.lua"))
        {
            input.CreateEntryFromFile(blocks, "atlas/" + Path.GetFileName(blocks));
        }
    });

    /// <summary>Writes a file under another name until it's whole, so that a setup that's stopped leaves none that's cut off.</summary>
    public static void WriteWhole(string file, Action<string> write)
    {
        write(file + ".part");
        File.Move(file + ".part", file, overwrite: true);
    }

    private static void KeepAtlases(string from, string to)
    {
        foreach (string under in Directory.EnumerateFiles(from, "*.under"))
        {
            string tiles = Path.Combine(to, Path.GetFileNameWithoutExtension(under) + ".tiles");
            if (File.Exists(tiles))
            {
                continue;
            }

            WriteWhole(tiles, part =>
            {
                using var file = new ZLibStream(File.Create(part), CompressionLevel.Optimal);
                file.Write(File.ReadAllBytes(under));
                file.Write(File.ReadAllBytes(Path.ChangeExtension(under, ".over")));
                file.Write(File.ReadAllBytes(Path.ChangeExtension(under, ".live")));
            });
        }
    }

    // LÖVE's Lua opens files by the PC's own code page, so a player whose user name has other letters needs it to run from the
    // work folder, with every path given from there. Returns how many maps couldn't be built.
    private async Task<int> RunBuildersAsync(string love, string work, Batch batch, string folder, Action onMap, CancellationToken cancellation)
    {
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(cancellation);
        int builders = BuildersNow();
        var failed = new ConcurrentQueue<string>();
        var cuts = new ConcurrentQueue<Task>();
        using var cutting = new SemaphoreSlim(1);
        var job = new Job(love, work, batch, onMap, OnBuilt);
        var parts = Enumerable.Range(1, builders).Select(part => RunBuilderAsync(job, [$"{part}", $"{builders}"], failed, stop.Token)).ToArray();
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
                await RunBuilderAsync(job with { OnMap = () => { } }, ["2", "2", map], flat, cancellation).ConfigureAwait(false);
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
                CutPieces(folder, map, batch.Export);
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

    // What every builder of a region is given: LÖVE, the folder it runs in, and whom to tell of each build and of each map that's done
    private sealed record Job(string Love, string Work, Batch Batch, Action OnMap, Action<string> OnBuilt);

    private async Task RunBuilderAsync(Job job, string[] share, ConcurrentQueue<string> failed, CancellationToken cancellation)
    {
        // A builder ends after a big map, for its memory, and says where the next one goes on
        string? next = null;
        do
        {
            next = await RunBuilderOnceAsync(job, next is null ? share : [.. share, next], failed, cancellation).ConfigureAwait(false);
        }
        while (next is not null);
    }

    private async Task<string?> RunBuilderOnceAsync(Job job, string[] share, ConcurrentQueue<string> failed, CancellationToken cancellation)
    {
        var (love, work, batch, onMap, onBuilt) = job;
        var region = batch.Region;
        string[] arguments = ["builder", "papermon", batch.Input, batch.Output, region.Root, region.Id, .. share];
        string last = "";
        string? next = null;
        int code = await Programs.RunAsync(love, work, arguments, line =>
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
