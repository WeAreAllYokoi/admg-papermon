// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Collections.Concurrent;
using ADMG101.ModApi;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>A map that another mod brings with its 3D file, so that nothing has to be built for it.</summary>
/// <param name="World">The map, by the name the game window knows it by.</param>
internal sealed record ReadyMap(Mod Owner, string World, string Name, Region Region, string[] Beside)
{
    /// <summary>The folder in the mod's package for the maps' files. Their shapes are in `models` there.</summary>
    private const string Folder = "papermon/";

    // Read once and kept while the game runs, because the graphics card keeps a shape for each
    private readonly Lock _reading = new();
    private Task<MovingThing[]>? _things;

    /// <summary>What the field knows it by. Its blocks never change its picture, so it has no pieces.</summary>
    public FieldEntry Entry { get; } = new(World, Beside, new MapPieces([], []));

    /// <summary>The maps that mods brought with their 3D files. Call it once the mods' maps have their numbers. Game thread.</summary>
    public static IReadOnlyList<ReadyMap> Find(Mod mod, ExpansionGame game)
    {
        var owners = new Dictionary<string, Mod>(StringComparer.OrdinalIgnoreCase);
        foreach (var owner in mod.LoadedMods)
        {
            owners[owner.Manifest.Id] = owner;
        }

        var added = game.Maps.All.Where(m => m.Key is not null).ToDictionary(m => m.Id.Value, m => (Info: m, World: GameExport.WorldKey(m.Name, m.Key)));
        var found = new List<ReadyMap>();
        foreach (var (info, world) in added.Values)
        {
            if (info.Key is { } key && owners.TryGetValue(key.ModId, out var owner) && HasMap(mod, owner, key.Name))
            {
                var map = GameMap.Of(info);
                var beside = GameExport.Connections(map).Select(c => c.Map).Concat(GameExport.Warps(map).Select(w => w.Map)).Distinct();
                found.Add(new ReadyMap(owner, world, key.Name, Region.Of(owner), [.. beside.Where(added.ContainsKey).Select(id => added[id].World)]));
            }
        }

        return found;
    }

    // A package that can't be opened any more costs its maps the 3D, and nothing else
    private static bool HasMap(Mod mod, Mod owner, string name)
    {
        try
        {
            return owner.HasFile($"{Folder}{name}.field");
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or InvalidDataException)
        {
            mod.Log.Error($"{owner.Manifest.Id}'s 3D map {name} can't be looked for: {error.Message}");
            return false;
        }
    }

    /// <summary>
    /// Reads the map, with the shapes that aren't in <paramref name="models"/> yet and the things its mod moves.
    /// <paramref name="tiles"/> fills the pictures on the game's thread meanwhile.
    /// </summary>
    public async Task<FieldMap> LoadAsync(ConcurrentDictionary<string, Lazy<BlockFile>> models, OwnTiles tiles)
    {
        var file = Open(Name + ".field");
        var field = new Field(file);
        if (field.Meta.Shade is not { Length: 3 } shade || shade.Any(part => part is not (>= 0 and <= 1)))
        {
            throw new InvalidDataException("Its shade isn't three numbers from 0 to 1.");
        }

        Task<MovingThing[]> things;
        lock (_reading)
        {
            things = _things ??= ThingsAsync(field.Meta, tiles);
        }

        await FillAsync(field.Meta, tiles, [file.Bytes("PICS")]).ConfigureAwait(false);
        var moving = await things.ConfigureAwait(false);
        return new FieldMap(field, pair => throw new InvalidDataException($"It uses the game's tiles ({pair}), which a ready-made map can't."), models,
            name => Open($"models/{name}.model"))
        {
            Things = moving,
        };
    }

    private async Task<MovingThing[]> ThingsAsync(FieldMeta meta, OwnTiles tiles)
    {
        MovingThing[] things = [.. meta.Things.Select(name => MovingThings.Read(Owner, name, Open($"things/{name}.object")))];
        await FillAsync(meta, tiles, things.Select(thing => thing.Shape.Picture)).ConfigureAwait(false);
        return things;
    }

    private Task FillAsync(FieldMeta meta, OwnTiles tiles, IEnumerable<byte[]> pictures) =>
        meta.GameTiles is { } table ? Task.WhenAll(pictures.Select(picture => tiles.FillAsync(Owner, table, picture))) : Task.CompletedTask;

    private BlockFile Open(string file) => new(new MemoryStream(Owner.ReadFile(Folder + file)), $"{Owner.Manifest.Id}'s {file}");
}
