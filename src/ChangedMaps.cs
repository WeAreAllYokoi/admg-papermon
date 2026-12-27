// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ADMG101.ModApi;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Maps;

namespace PapermonField;

/// <summary>A map that shows something else than in the game without mods: itself, or a map beside it, was changed or added by a mod.</summary>
/// <param name="World">The map, by the name the game window knows it by.</param>
/// <param name="File">The file of its build in the region's folder, or null when it isn't built.</param>
internal sealed record ChangedMapFile(GameMap Map, string World, string? File);

/// <summary>What the mods of this game change in one region.</summary>
/// <param name="Export">The region's maps as they are now.</param>
/// <param name="Input">The file with what building one of the maps again takes.</param>
internal sealed record RegionChanges(GameExport Export, IReadOnlyList<ChangedMapFile> Maps, string Input);

/// <summary>
/// Finds the maps that other mods change, so that only those are built again. Their builds go in a folder of their own beside the
/// region's, under names made from all that they show. The region's own builds are always of the game without mods, so a map is as it was
/// once the mod is gone, and one that was built before is there when the mod comes back.
/// </summary>
internal sealed class ChangedMaps(Mod mod, ExpansionGame game)
{
    /// <summary>The folder for these builds, in the region's.</summary>
    public const string Folder = "with-mods";

    // The builds used longest ago go first when there are more
    private const long MostKept = 500L << 20;
    private const char Mark = '+';
    private readonly Dictionary<string, RegionChanges> _found = [];
    private GameMap[]? _before;
    private MapInfo[] _headers = [];
    private GameMap[] _now = [];

    /// <summary>The maps as the game has them without mods. Null when the game never told that its mods were loaded.</summary>
    public GameMap[] Before => _before ?? throw new InvalidOperationException("The maps were asked for before the mods had loaded.");

    /// <summary>Notes where the game's maps are. Call it once all mods have loaded, which is before their changes are made. Game thread.</summary>
    public void Remember() => _before = [.. (_headers = [.. game.Maps.All]).Select(GameMap.Of)];

    /// <summary>A region's maps as the game has them without mods.</summary>
    public GameExport ExportBefore(Region region) => new(game, region, Before, _headers);

    /// <summary>The map in a build's name.</summary>
    public static string MapOf(string file)
    {
        string name = file[(file.LastIndexOf('/') + 1)..];
        int mark = name.IndexOf(Mark);
        return mark < 0 ? name : name[..mark];
    }

    /// <summary>What the mods change in a region. Call it first on the game's thread, once their changes are made; it's kept.</summary>
    public RegionChanges Of(Region region)
    {
        lock (_found)
        {
            return _found.TryGetValue(region.Id, out var found) ? found : _found[region.Id] = Find(region);
        }
    }

    private RegionChanges Find(Region region)
    {
        if (game.Maps.Composition is not { } changes || changes.Patched.Count + changes.Maps.Count + changes.Removed.Count == 0)
        {
            return new RegionChanges(new GameExport(game, region, []), [], "");
        }

        _now = _now.Length > 0 ? _now : [.. game.Maps.All.Select(GameMap.Of)];
        var (before, now) = (ExportBefore(region), new GameExport(game, region, _now));
        bool IsOther(GameMap map) => before.Maps.GetValueOrDefault(map.Id) != now.Maps.GetValueOrDefault(map.Id);
        var ready = ReadyMap.Find(mod, game).Select(m => m.World).ToHashSet();
        var maps = new List<ChangedMapFile>();
        foreach (var map in now.Maps.Values)
        {
            var was = before.Maps.GetValueOrDefault(map.Id);
            if (was is not null && !IsOther(map) && !now.Shown(map).Concat(before.Shown(was)).Any(IsOther))
            {
                continue;
            }

            string key = now.KeyOf(map), world = GameExport.WorldKey(map.Name, map.Key);
            if (was is null || before.KeyOf(was) != key)
            {
                // Hoenn's heights are known only for the game's own maps. On a new one they would be guesses, so it stays in 2D,
                // unless its mod brings it ready-made. Those are never built.
                bool canBuild = now.CanBuild(map) && (was is not null || region.Frlg) && !ready.Contains(world);
                maps.Add(new ChangedMapFile(map, world, canBuild ? $"{Folder}/{now.FileOf(map)}{Mark}{key}" : null));
            }
        }

        string all = Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(string.Join('\n', maps.Select(m => m.File)))))[..16];
        return new RegionChanges(now, maps, maps.Count == 0 ? "" : $"{Folder}/input{Mark}{all}.zip");
    }

    /// <summary>The changed maps of a region that aren't built yet. Also marks the ones that are as used.</summary>
    public ChangedMapFile[] Missing(string folder, Region region)
    {
        var changes = Of(region);
        var missing = changes.Maps.Where(m => m.File is not null && !File.Exists(EntryOf(folder, m.File))).ToArray();
        foreach (string file in changes.Maps.Select(m => m.File).OfType<string>().Select(f => EntryOf(folder, f)).Append(Path.Combine(folder, changes.Input)).Where(File.Exists))
        {
            LateBuilder.Used(file);
        }

        return missing;
    }

    /// <summary>Whether everything the region's changed maps need is there.</summary>
    public bool AreBuilt(string folder, Region region) =>
        Missing(folder, region).Length == 0 && (Of(region).Maps.All(m => m.File is null) || File.Exists(Path.Combine(folder, Of(region).Input)));

    private static string EntryOf(string folder, string file) => Path.Combine(folder, file + ".json");

    /// <summary>A changed map's entry, or null while it isn't built.</summary>
    public static FieldEntry? Read(string folder, ChangedMapFile map) => map.File is { } file && File.Exists(EntryOf(folder, file)) && File.Exists(Path.Combine(folder, file + ".field"))
        ? JsonSerializer.Deserialize<FieldEntry>(File.ReadAllText(EntryOf(folder, file))) : null;

    /// <summary>Puts the builds the builders made in <paramref name="output"/> in the region's folder.</summary>
    public void Keep(string output, string folder, Region region, IEnumerable<ChangedMapFile> built)
    {
        Directory.CreateDirectory(Path.Combine(folder, Folder));
        foreach (string model in Directory.EnumerateFiles(Path.Combine(output, "models"), "*.model"))
        {
            string to = Path.Combine(folder, "models", Path.GetFileName(model));
            if (!File.Exists(to))
            {
                File.Move(model, to);
            }
        }

        var export = Of(region).Export;
        foreach (var map in built)
        {
            if (map.File is not { } build)
            {
                continue;
            }

            string name = export.FileOf(map.Map);
            foreach (string file in Directory.EnumerateFiles(output, name + "*.field").Where(f => Path.GetFileName(f)[name.Length] is '.' or '~' or '@'))
            {
                File.Move(file, Path.Combine(folder, build + Path.GetFileName(file)[name.Length..]), overwrite: true);
            }

            // The squares of the Battle Pyramid are found by what's on them, whatever map they came from
            var entry = export.Index[map.World];
            foreach (string square in entry.Pieces.Square is { } plain ? entry.Pieces.Clusters.Keys.Append(plain) : [])
            {
                string file = Path.Combine(output, square + ".field");
                if (File.Exists(file))
                {
                    File.Move(file, Path.Combine(folder, square + ".field"), overwrite: true);
                }
            }

            // Written last, so a setup that was stopped is done again. It's there for a map that couldn't be built too, which isn't tried each time.
            FieldPreparation.WriteWhole(EntryOf(folder, build), to => File.WriteAllText(to, JsonSerializer.Serialize(entry with { File = build })));
        }
    }

    /// <summary>Removes the builds used longest ago when there are more than are kept, and never one this game uses.</summary>
    public void Trim(string folder, Region region)
    {
        var kept = new DirectoryInfo(Path.Combine(folder, Folder));
        if (!kept.Exists)
        {
            return;
        }

        var changes = Of(region);
        var used = changes.Maps.Select(m => m.File).Append(Path.ChangeExtension(changes.Input, null)).Select(f => Path.GetFileName(f)).ToHashSet();
        long size = 0;
        foreach (var build in kept.EnumerateFiles().GroupBy(f => f.Name.Split('.', '~', '@')[0]).OrderByDescending(g => used.Contains(g.Key)).ThenByDescending(g => g.Max(f => f.LastWriteTimeUtc)))
        {
            size += build.Sum(f => f.Length);
            if (size <= MostKept || used.Contains(build.Key))
            {
                continue;
            }

            try
            {
                // The entry first, so that what's left of a build is never taken for all of it
                foreach (var file in build.OrderByDescending(f => f.Extension == ".json"))
                {
                    file.Delete();
                }
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException)
            {
                mod.Log.Warn($"{build.Key} couldn't be removed: {error.Message}");
            }
        }
    }
}
