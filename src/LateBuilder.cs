// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Collections.Concurrent;
using System.Globalization;
using System.IO.Compression;
using System.Text;
using ADMG101.ModApi;

namespace PapermonField;

/// <summary>
/// Builds what the setup couldn't know of while the game runs: a secret base's furniture, or what a romhack's own code makes of a map.
/// It runs the setup's builder for the one map, below the game's priority, and keeps the pieces, so that each is built once.
/// </summary>
internal sealed class LateBuilder(Mod mod, ChangedMaps changed, CancellationToken cancellation) : IDisposable
{
    /// <summary>Where the pieces are kept, in the region's folder.</summary>
    public const string Folder = "changed";

    // The oldest go first when there are more
    private const long MostKept = 64L << 20;
    private const string WorkFolder = "building-late";
    private readonly SemaphoreSlim _one = new(1);
    private readonly ConcurrentDictionary<string, bool> _asked = [];
    private readonly ConcurrentDictionary<string, string> _love = [];

    /// <summary>Notes that a kept piece was shown, so that the ones seen longest ago go first.</summary>
    public static void Used(string file)
    {
        try
        {
            File.SetLastWriteTimeUtc(file, DateTime.UtcNow);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            // It only goes sooner
        }
    }

    /// <summary>Builds the pieces for these clusters, once, and says so when they're there. Any thread.</summary>
    public void Build(Region region, FieldEntry entry, LiveGrid now, string? pair, IReadOnlyList<Cluster> clusters, Action built)
    {
        if (IsChanged(entry) && !File.Exists(Path.Combine(FieldPreparation.FolderOf(mod.CacheFolder, region), changed.Of(region).Input)))
        {
            // The maps are still being built, and this is asked for again after that (`ChangedField.LookAgain`)
            return;
        }

        string name = NameOf(entry);
        Cluster[] mine = [.. clusters.Where(c => _asked.TryAdd($"{name}~{c.Key}", true))];
        if (mine.Length > 0)
        {
            _ = Task.Run(() => BuildAsync(region, entry, now, pair, mine, built), CancellationToken.None);
        }
    }

    private async Task BuildAsync(Region region, FieldEntry entry, LiveGrid now, string? pair, Cluster[] clusters, Action built)
    {
        string name = NameOf(entry);
        try
        {
            await _one.WaitAsync(cancellation).ConfigureAwait(false);
            try
            {
                long started = System.Diagnostics.Stopwatch.GetTimestamp();
                string folder = FieldPreparation.FolderOf(mod.CacheFolder, region), work = Path.Combine(mod.CacheFolder, WorkFolder);
                string love = await UnpackAsync(work, folder, region).ConfigureAwait(false);
                string map = ChangedMaps.MapOf(name);
                await WriteMapAsync(work, region, map, await MapsAsync(work, folder, region, entry).ConfigureAwait(false), now, pair).ConfigureAwait(false);
                string last = "";
                int code = await Programs.RunAsync(love, work, ["builder", "papermon", Input(region), Output(region), region.Root, region.Id, "2", "2", map], line => last = line, cancellation)
                    .ConfigureAwait(false);
                if (code != 0 || !last.StartsWith("built ", StringComparison.Ordinal))
                {
                    throw new InvalidOperationException(last);
                }

                Keep(Path.Combine(work, Output(region)), folder, map, name, clusters);
                mod.Log.Info($"{name} has {clusters.Length} new pieces for what the game changed on it ({System.Diagnostics.Stopwatch.GetElapsedTime(started).TotalSeconds:0.0} s).");
            }
            finally
            {
                _one.Release();
            }

            built();
        }
        catch (OperationCanceledException)
        {
            // The game closed
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            mod.Log.Warn($"What the game changed on {name} can't be built and stays flat: {error.Message}");
        }
    }

    // What the pieces for a map are named after
    private static string NameOf(FieldEntry entry) => Path.GetFileName(entry.Pieces.From ?? entry.File);

    // Whether it was built as mods have it, and not with the region
    private static bool IsChanged(FieldEntry entry) => entry.Map != entry.File;

    private static string Input(Region region) => "input-" + region.Id;

    private static string Output(Region region) => "output-" + region.Id;

    private async Task<string> UnpackAsync(string work, string folder, Region region)
    {
        string input = Path.Combine(work, Input(region));
        if (_love.IsEmpty)
        {
            FieldPreparation.Remove(work);
        }

        if (!_love.TryGetValue(region.Id, out string? love))
        {
            FieldPreparation.Remove(input);
            love = _love.IsEmpty ? await Programs.UnpackKitAsync(mod.ReadFile(FieldPreparation.Kit), work, cancellation).ConfigureAwait(false) : _love.Values.First();
            await ZipFile.ExtractToDirectoryAsync(Path.Combine(folder, FieldPreparation.InputFile), input, cancellation).ConfigureAwait(false);
            await UnpackAtlasesAsync(folder, input).ConfigureAwait(false);
            File.Move(Path.Combine(input, "maps.lua"), Path.Combine(input, "all.lua"));
            _love[region.Id] = love;
        }

        FieldPreparation.Remove(Path.Combine(work, Output(region)));
        Directory.CreateDirectory(Path.Combine(work, Output(region), "models"));
        return love;
    }

    // The pictures of the tilesets that aren't there yet
    private async Task UnpackAtlasesAsync(string folder, string input)
    {
        foreach (string pair in Directory.EnumerateFiles(folder, "*.tiles"))
        {
            string atlas = Path.Combine(input, "atlas", Path.GetFileNameWithoutExtension(pair));
            if (File.Exists(atlas + ".over"))
            {
                continue;
            }

            await using var file = new ZLibStream(File.OpenRead(pair), CompressionMode.Decompress);
            using var all = new MemoryStream();
            await file.CopyToAsync(all, cancellation).ConfigureAwait(false);
            byte[] bytes = all.ToArray();
            int half = (bytes.Length - LiveArt.Size) / 2;
            await File.WriteAllBytesAsync(atlas + ".under", bytes[..half], cancellation).ConfigureAwait(false);
            await File.WriteAllBytesAsync(atlas + ".over", bytes[half..(half * 2)], cancellation).ConfigureAwait(false);
        }
    }

    // The region's maps, or the ones as mods have them for a map that was built that way, with what those need besides
    private async Task<string> MapsAsync(string work, string folder, Region region, FieldEntry entry)
    {
        string all = Path.Combine(work, Input(region), "all.lua");
        if (!IsChanged(entry))
        {
            return all;
        }

        string own = Path.Combine(work, Input(region), "changed.lua");
        if (!File.Exists(own))
        {
            await using var input = await ZipFile.OpenReadAsync(Path.Combine(folder, changed.Of(region).Input), cancellation).ConfigureAwait(false);
            foreach (var file in input.Entries.Where(e => e.Name != "maps.lua"))
            {
                await file.ExtractToFileAsync(Path.Combine(work, Input(region), "atlas", file.Name), overwrite: true, cancellation).ConfigureAwait(false);
            }

            // A mod's map can bring tilesets together that no other map has
            await UnpackAtlasesAsync(folder, Path.Combine(work, Input(region))).ConfigureAwait(false);
            var maps = input.GetEntry("maps.lua") ?? throw new InvalidDataException($"{changed.Of(region).Input} has no maps.lua.");
            await maps.ExtractToFileAsync(own, overwrite: true, cancellation).ConfigureAwait(false);
        }

        return own;
    }

    // The map with the blocks it has now, among the others as they are
    private async Task WriteMapAsync(string work, Region region, string name, string maps, LiveGrid now, string? pair)
    {
        string input = Path.Combine(work, Input(region));
        var lua = new StringBuilder("local all = (function() ").Append(await File.ReadAllTextAsync(maps, cancellation).ConfigureAwait(false))
            .Append(CultureInfo.InvariantCulture, $" end)()\nlocal map = all['{name}']\nmap.versions, map.build, map.blocks = {{}}, true, {{").AppendJoin(',', now.Now.Cells).Append("}\n");
        if (pair is not null)
        {
            lua.Append(CultureInfo.InvariantCulture, $"map.pair = '{pair}'\n");
        }

        await File.WriteAllTextAsync(Path.Combine(input, "maps.lua"), lua.Append("return all\n").ToString(), cancellation).ConfigureAwait(false);
    }

    private void Keep(string output, string folder, string map, string name, Cluster[] clusters)
    {
        string kept = Path.Combine(folder, Folder);
        Directory.CreateDirectory(kept);
        foreach (string model in Directory.EnumerateFiles(Path.Combine(output, "models")))
        {
            string to = Path.Combine(folder, "models", Path.GetFileName(model));
            if (!File.Exists(to))
            {
                File.Move(model, to);
            }
        }

        var built = new BlockFile(Path.Combine(output, map + ".field"));
        foreach (var cluster in clusters)
        {
            // Under another name until it's whole, for a game that's closed in the middle
            string to = Path.Combine(kept, $"{name}~{cluster.Key}.field");
            FieldPieces.Cut(built, [cluster.Cells]).Write(to + ".part");
            File.Move(to + ".part", to, overwrite: true);
        }

        long size = 0;
        foreach (var file in new DirectoryInfo(kept).EnumerateFiles().OrderByDescending(f => f.LastWriteTimeUtc))
        {
            size += file.Length;
            if (size > MostKept)
            {
                file.Delete();
                _asked.TryRemove(Path.GetFileNameWithoutExtension(file.Name), out _);
            }
        }
    }

    public void Dispose()
    {
        // The builder at work has been cancelled: its folder can be removed once it has ended
        bool hasEnded = _one.Wait(TimeSpan.FromSeconds(2));
        try
        {
            FieldPreparation.Remove(Path.Combine(mod.CacheFolder, WorkFolder));
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            // The next one removes it
        }

        if (hasEnded)
        {
            _one.Release();
        }
    }
}
