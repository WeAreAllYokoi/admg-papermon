// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>
/// One more build of a map, with some of its blocks changed: the clusters that are cut out of it, or the layer of single cells.
/// </summary>
/// <param name="Changed">The blocks that differ from the map's own, by their place in the grid.</param>
/// <param name="Pair">The tilesets it's on, when they aren't the map's own.</param>
internal sealed record MapVersion(Dictionary<int, ushort> Changed, string? Pair, List<Cluster> Clusters, int Layer = -1);

/// <summary>What the setup kept of a map's versions: where each cluster goes, by its key, and which block each layer has in place of which.</summary>
internal sealed record MapPieces(Dictionary<string, int[]> Clusters, List<Dictionary<int, int>> Layers)
{
    /// <summary>The map whose pieces these are, when it's another that looks the same.</summary>
    public string? From { get; init; }

    /// <summary>The key of this map as a square of a bigger floor, when it is one.</summary>
    public string? Square { get; init; }

    /// <summary>The layer that has a changed block on it, or -1.</summary>
    public int LayerOf(ushort own, ushort now) => Layers.FindIndex(l => l.TryGetValue(own & MapChanges.Block, out int to) && to == (now & MapChanges.Block));
}

/// <summary>
/// Lists the versions of a map that the game can make while it's played, so that the setup builds them all: what the map's own scripts
/// change, and what Emerald Expansion's code does by itself.
/// </summary>
internal sealed class MapVersions(ExpansionGame game, Func<uint, uint, string> pairName)
{
    // Every combination of this many changes near each other. Of more, each alone, each two, and all of them.
    private const int MostCombined = 6;

    // More changes near each other than this aren't built in twos, and a map gets no more versions than that
    private const int MostPaired = 24, MostVersions = 64;
    private const int LayoutBytes = 0x1C;
    private const ushort Solid = 0xC00;
    private readonly ScriptBlocks _scripts = new(game);

    /// <summary>Maps that can change in more than <see cref="MostVersions"/> ways: the rest is built when it's seen.</summary>
    public HashSet<string> Limited { get; } = [];

    private sealed record Swap(string Tileset, int From, int To);

    // A swap of a single block for another, whatever is around it. One layer has one block in place of each.
    private static readonly Swap[][] Swaps =
    [
        [
            // Screens and lights. Hoenn's TVs and PCs aren't here: they stand out into the next cell.
            new("Building", 0x062, 0x063), new("GenericBuilding1", 0x28F, 0x28A), new("shop", 0x29D, 0x258), new("shop", 0x2A5, 0x260),
            new("battle_frontier", 0x329, 0x32A), new("battle_frontier", 0x331, 0x332), new("battle_frontier", 0x339, 0x33A), new("SilphCo", 0x2E8, 0x2E9),
            new("SilphCo", 0x2F0, 0x2F1), new("SilphCo", 0x2F8, 0x2F9), new("SeaCottage", 0x28A, 0x2B5), new("SeaCottage", 0x296, 0x2B7),
            new("SeaCottage", 0x285, 0x2B9), new("SeaCottage", 0x2B4, 0x2BA),
            // Secret base entrances. The one in a tree isn't here: its vines hang outside their own cells
            new("general", 0x1A0, 0x1A1), new("general", 0x1A8, 0x1A9),
            new("general", 0x1B0, 0x1B1), new("fallarbor", 0x208, 0x210), new("fortree", 0x271, 0x278),
            // Cut grass, and ash that was walked through
            new("general", 0x00D, 0x001), new("General", 0x00D, 0x001), new("general", 0x015, 0x001), new("general", 0x025, 0x00E), new("general", 0x1C6, 0x1CE),
            new("general", 0x1C7, 0x1CF), new("fortree", 0x208, 0x001), new("fortree", 0x281, 0x279), new("fortree", 0x282, 0x27A),
            new("fortree", 0x283, 0x27B), new("fallarbor", 0x20A, 0x212), new("fallarbor", 0x212, 0x218), new("lavaridge", 0x207, 0x206),
            new("lavaridge", 0x206, 0x271),
            // The way on at the end of the Trick House's rooms, whose script the block itself starts
            new("trick_house_puzzle", 0x277, 0x20B),
            // Bridges, logs, ice and floors that give way
            new("fortree", 0x24E, 0x24F), new("fortree", 0x256, 0x257), new("pacifidlog", 0x250, 0x252), new("pacifidlog", 0x251, 0x253),
            new("pacifidlog", 0x258, 0x259), new("pacifidlog", 0x260, 0x261), new("sootopolis_gym", 0x20D, 0x20E), new("sootopolis_gym", 0x215, 0x20E),
            new("SeafoamIslands", 0x359, 0x35A), new("cave", 0x22F, 0x206), new("mirage_tower", 0x22F, 0x206), new("pacifidlog", 0x236, 0x237),
        ],
        [
            new("battle_frontier", 0x329, 0x32B), new("battle_frontier", 0x32A, 0x32B), new("battle_frontier", 0x331, 0x333),
            new("battle_frontier", 0x339, 0x33B), new("SilphCo", 0x2E8, 0x2EA),
            new("SilphCo", 0x2F0, 0x2F2), new("SilphCo", 0x2F8, 0x2FA), new("SeaCottage", 0x28A, 0x2B6), new("SeaCottage", 0x296, 0x2B8),
            new("fallarbor", 0x20A, 0x218), new("lavaridge", 0x207, 0x271), new("pacifidlog", 0x250, 0x254), new("pacifidlog", 0x251, 0x255),
            new("pacifidlog", 0x258, 0x25A), new("pacifidlog", 0x260, 0x262), new("sootopolis_gym", 0x20D, 0x206), new("sootopolis_gym", 0x215, 0x206),
            new("SeafoamIslands", 0x359, 0x35B),
        ],
    ];

    // The gym in Mauville: what each block of its barriers becomes when a switch is stepped on
    private static readonly Dictionary<int, int> Beams = new()
    {
        [0x220] = 0x230, [0x221] = 0x231, [0x228] = 0x238, [0x229] = 0x239, [0x230] = 0x220, [0x231] = 0x221, [0x238] = 0x228 | Solid, [0x239] = 0x229 | Solid,
        [0x222] = 0x232, [0x223] = 0x233, [0x22A] = 0x23A, [0x22B] = 0x23B, [0x232] = 0x222, [0x233] = 0x223, [0x23A] = 0x22A | Solid, [0x23B] = 0x22B | Solid,
        [0x240] = 0x242 | Solid, [0x248] = 0x21A, [0x241] = 0x243 | Solid, [0x249] = 0x21A, [0x242] = 0x240 | Solid, [0x243] = 0x241 | Solid,
        [0x250] = 0x251, [0x251] = 0x250 | Solid,
    };

    // The doors that each room of Petalburg's gym opens, and the blocks of an open one
    private static readonly (int X, int Y)[][] PetalburgDoors =
        [[(1, 104), (7, 104)], [(1, 78), (7, 78)], [(1, 91), (7, 91)], [(7, 39)], [(1, 52), (7, 52)], [(1, 65)], [(7, 13)], [(1, 26)]];

    /// <summary>The versions of a map, and what the setup keeps of them.</summary>
    public (List<MapVersion> Versions, MapPieces Pieces) Of(GameMap map, MapGrid own, string firstTileset, string secondTileset)
    {
        var layers = Swaps.Select(list => list.Where(s => s.Tileset == firstTileset || s.Tileset == secondTileset).ToDictionary(s => s.From, s => s.To))
            .Select(l => l.Where(s => own.Cells.Any(c => (c & MapChanges.Block) == s.Key)).ToDictionary()).Where(l => l.Count > 0).ToList();
        var pieces = new MapPieces([], layers);
        var clusters = new Dictionary<string, (Cluster Cluster, ushort[] Cells, string? Pair)>();
        var states = States(map, own).Concat(OpenedTree(own, firstTileset)).Concat(LiftLights(own, secondTileset))
            .SelectMany(s => Screens(s.Cells, s.Pair ?? $"{firstTileset}__{secondTileset}").Select(cells => (cells, s.Pair)).Prepend((s.Cells, s.Pair)));
        foreach (var (cells, pair) in states)
        {
            foreach (var cluster in MapChanges.Compare(own, cells, pair, i => pieces.LayerOf(own.Cells[i], cells[i]) >= 0))
            {
                clusters.TryAdd(cluster.Key, (cluster, cells, pair));
            }
        }

        var versions = layers.Select((layer, n) => new MapVersion(own.Cells.Index().Where(c => layer.ContainsKey(c.Item & MapChanges.Block))
            .ToDictionary(c => c.Index, c => (ushort)((c.Item & ~MapChanges.Block) | layer[c.Item & MapChanges.Block])), null, [], n)).ToList();
        foreach (var (key, (cluster, cells, pair)) in clusters.OrderBy(c => c.Key, StringComparer.Ordinal))
        {
            // Clusters that are apart can share one build of the map
            var version = versions.Find(v => v.Layer < 0 && v.Pair == pair && !v.Clusters.Exists(c => c.Cells.Meets(cluster.Cells)));
            if (version is null && versions.Count >= MostVersions)
            {
                Limited.Add(map.Name ?? "A map with no name");
                continue;
            }

            if (version is null)
            {
                versions.Add(version = new MapVersion([], pair, []));
            }

            version.Clusters.Add(cluster);
            pieces.Clusters[key] = [cluster.Cells.X0, cluster.Cells.Z0, cluster.Cells.X1, cluster.Cells.Z1];
            for (int i = 0; i < cells.Length; i++)
            {
                if (cluster.Cells.Holds(i % own.Width, i / own.Width) && MapChanges.Look(cells[i]) != MapChanges.Look(own.Cells[i])
                    && pieces.LayerOf(own.Cells[i], cells[i]) < 0)
                {
                    version.Changed[i] = cells[i];
                }
            }
        }

        return (versions, pieces);
    }

    /// <summary>A square of the Battle Pyramid's floors: as it is, and with floor in place of the way out, which only one square of a floor has.</summary>
    public static (List<MapVersion> Versions, MapPieces Pieces) Square(MapGrid own)
    {
        const int Exit = 0x28E, Floor = 0x28D;
        var changed = own.Cells.Index().Where(c => (c.Item & MapChanges.Block) == Exit)
            .ToDictionary(c => c.Index, c => (ushort)((c.Item & ~MapChanges.Block) | Floor));
        ushort[] without = [.. own.Cells];
        foreach (var (at, block) in changed)
        {
            without[at] = block;
        }

        var pieces = new MapPieces([], []) { Square = MapChanges.SquareKey(own.Cells) };
        return (changed.Count == 0 ? [] : [new MapVersion(changed, null, [new Cluster(MapChanges.SquareKey(without), own.Everything)])], pieces);
    }

    private IEnumerable<(ushort[] Cells, string? Pair)> States(GameMap map, MapGrid own)
    {
        var (all, layouts) = _scripts.Read(map);
        var runs = Fitting(own, all);
        var bases = new List<(ushort[] Cells, string? Pair)> { (own.Cells, null) };
        bases.AddRange(layouts.Select(id => Layout(map, own, id)).OfType<(ushort[], string?)>());
        foreach (var (cells, pair) in bases)
        {
            yield return (cells, pair);
            foreach (var group in Near(runs.SelectMany(run => Near([run]).Select(spot => spot.SelectMany(r => r).ToArray())).ToList(), split: false))
            {
                foreach (var changes in Combinations(group))
                {
                    yield return (MapChanges.Set(cells, own.Width, changes), pair);
                }
            }
        }

        foreach (ushort[] cells in Built(map, own))
        {
            yield return (cells, null);
        }
    }

    // A tree with room for two secret bases, one in each half: with the left one open, the right one and both
    // (sSecretBaseEntranceMetatiles, src/secret_base.c)
    private static IEnumerable<(ushort[] Cells, string? Pair)> OpenedTree(MapGrid own, string tileset)
    {
        const int Left = 0x026, Right = 0x027, Vines = 0x010;
        if (tileset != "general")
        {
            yield break;
        }

        foreach (int[] open in new int[][] { [Left], [Right], [Left, Right] })
        {
            if (own.Cells.Any(c => open.Contains(c & MapChanges.Block)))
            {
                yield return ([.. own.Cells.Select(c => (ushort)(open.Contains(c & MapChanges.Block) ? c | Vines | Solid : c))], null);
            }
        }
    }

    // A state of a map with its screens on. The game switches all of its TVs together (SetTVMetatilesOnMap, src/tv.c), and one PC at a time.
    // A script can change what's beside one that's on: the moving boxes stand by a TV that is, in the player's house.
    private static IEnumerable<ushort[]> Screens(ushort[] state, string pair)
    {
        const int TV = 0x002;
        var lit = new Dictionary<int, int>();
        if (pair.StartsWith("building__", StringComparison.Ordinal))
        {
            (lit[TV], lit[0x004]) = (0x003, 0x005);
        }

        if (pair == "building__brendans_mays_house")
        {
            (lit[0x25A], lit[0x259]) = (0x27F, 0x27E);
        }

        int[] all = [.. Enumerable.Range(0, state.Length).Where(i => lit.ContainsKey(state[i] & MapChanges.Block))];
        int[] sets = [.. all.Where(i => (state[i] & MapChanges.Block) == TV)], computers = [.. all.Except(sets)];
        foreach (int[] on in computers.Select(i => new[] { i }).Append([]).SelectMany(pc => new[] { pc, [.. sets, .. pc] }).Where(on => on.Length > 0))
        {
            ushort[] cells = [.. state];
            foreach (int i in on)
            {
                cells[i] = (ushort)((cells[i] & ~MapChanges.Block) | lit[cells[i] & MapChanges.Block] | Solid);
            }

            yield return cells;
        }
    }

    // The lights in the back wall of Hoenn's elevators have three stages (sElevatorWindowTiles_Ascending, src/field_specials.c). A map starts with the
    // top row at the second and the others at the first, so a stage where only the top row changes comes too.
    private static IEnumerable<(ushort[] Cells, string? Pair)> LiftLights(MapGrid own, string tileset)
    {
        const int First = 0x329, Second = 0x32A;
        if (tileset == "battle_frontier" && own.Cells.Any(c => (c & MapChanges.Block) == Second))
        {
            yield return ([.. own.Cells.Select(c => (c & MapChanges.Block) == Second ? (ushort)((c & ~MapChanges.Block) | First) : c)], null);
        }
    }

    // Maps can share their doors' scripts, so that each reaches those of all the others. A door that a map has is there as it is by
    // itself in one of the runs over the same cells. Where there are several runs and none is like that, they're another map's.
    private static List<BlockChange[]> Fitting(MapGrid own, List<BlockChange[]> runs)
    {
        bool Like(BlockChange c) => (own.Cells[c.Y * own.Width + c.X] & MapChanges.Block) == c.Block;
        return [.. runs.GroupBy(run => run.Min(c => (c.Y, c.X))).Where(over =>
            over.DistinctBy(run => string.Join(',', run.Select(c => c.Block))).Count() < 2 || over.Any(run => run.Count(Like) * 2 > run.Length)).SelectMany(over => over)];
    }

    // Another layout of the same size, as the game puts it in place of a map's own
    private (ushort[] Cells, string? Pair)? Layout(GameMap map, MapGrid own, uint id)
    {
        // From 0x4000 on it's a variable, whose value only the running game has
        if (id is 0 or >= 0x4000 || id == map.LayoutId || !game.Symbols.TryGetAddress("gMapLayouts", out uint table) || !Guest.Memory.TryGetSpan(table + (id - 1) * 4, 4, out _)
            || Guest.Memory.Read32(table + (id - 1) * 4) is not (> 0 and var at) || !Guest.Memory.TryGetSpan(at, LayoutBytes, out _))
        {
            return null;
        }

        var layout = new MapLayoutView(at);
        if (layout.Width != own.Width || layout.Height != own.Height || !Guest.Memory.TryGetSpan(layout.Map, own.Cells.Length * 2, out _))
        {
            return null;
        }

        var cells = new ushort[own.Cells.Length];
        for (int i = 0; i < cells.Length; i++)
        {
            cells[i] = Guest.Memory.Read16(layout.Map + (uint)i * 2);
        }

        bool same = layout.PrimaryTileset == map.PrimaryTileset && layout.SecondaryTileset == map.SecondaryTileset;
        return (cells, same ? null : pairName(layout.PrimaryTileset, layout.SecondaryTileset));
    }

    // Puts runs of changes that are near each other together. With split, each block counts as a run of its own.
    private static List<List<BlockChange[]>> Near(List<BlockChange[]> runs, bool split = true)
    {
        var groups = new List<(CellRect Cells, List<BlockChange[]> Runs)>();
        foreach (var run in split ? runs.SelectMany(r => r.Select(c => new[] { c })) : runs)
        {
            var cells = run.Select(c => new CellRect(c.X - MapChanges.Margin, c.Y - MapChanges.Margin, c.X + MapChanges.Margin + 1, c.Y + MapChanges.Margin + 1))
                .Aggregate((a, b) => a.With(b));
            var together = new List<BlockChange[]>();
            for (int g = 0; g < groups.Count; g++)
            {
                if (groups[g].Cells.Meets(cells))
                {
                    cells = cells.With(groups[g].Cells);
                    together.AddRange(groups[g].Runs);
                    groups.RemoveAt(g);
                    g = -1;
                }
            }

            if (split || !together.Exists(r => r.SequenceEqual(run)))
            {
                together.Add(run);
            }

            groups.Add((cells, together));
        }

        return groups.ConvertAll(g => g.Runs);
    }

    private static IEnumerable<IEnumerable<BlockChange>> Combinations(List<BlockChange[]> runs)
    {
        if (runs.Count <= MostCombined)
        {
            for (int mask = 1; mask < 1 << runs.Count; mask++)
            {
                var some = runs.Where((_, i) => (mask >> i & 1) != 0).ToArray();
                yield return some.SelectMany(r => r);
                yield return some.Reverse().SelectMany(r => r);
            }

            yield break;
        }

        foreach (var first in runs)
        {
            yield return first;
            foreach (var second in runs.Count > MostPaired ? [] : runs.Where(r => r != first))
            {
                yield return first.Concat(second);
            }
        }

        yield return runs.SelectMany(r => r);
        yield return Enumerable.Reverse(runs).SelectMany(r => r);
    }

    // What the game's code makes of single maps, which a game without them doesn't have
    private IEnumerable<ushort[]> Built(GameMap map, MapGrid own) => map.Name switch
    {
        "MAP_TRAINER_HILL_1F" => TrainerHill(own, 0),
        "MAP_TRAINER_HILL_2F" => TrainerHill(own, 1),
        "MAP_TRAINER_HILL_3F" => TrainerHill(own, 2),
        "MAP_TRAINER_HILL_4F" => TrainerHill(own, 3),
        "MAP_MAUVILLE_CITY_GYM" when own is { Width: >= 9, Height: >= 17 } => MauvilleGym(own),
        "MAP_PETALBURG_CITY_GYM" when own is { Width: >= 8, Height: >= 106 } => PetalburgDoors.Select(room => MapChanges.Set(own.Cells, own.Width,
            room.SelectMany(d => new BlockChange[] { new(d.X, d.Y, 0x21C, true), new(d.X, d.Y + 1, 0x224, true) }))),
        "MAP_INSIDE_OF_TRUCK" when own is { Width: >= 5, Height: >= 4 } => new[] { new ushort[] { 0x208, 0x210, 0x218 }, [0x20D, 0x215, 0x21D] }
            .Select(floor => MapChanges.Set(own.Cells, own.Width, floor.Select((block, i) => new BlockChange(4, 1 + i, block, false)))),
        _ => [],
    };

    // Each of its four challenges has its own maze under the first rows (GenerateTrainerHillFloorLayout, src/trainer_hill.c)
    private IEnumerable<ushort[]> TrainerHill(MapGrid own, int floor)
    {
        const int Challenges = 4, Size = 16, Rows = 5, Primary = 512, Level = 3 << 12;
        if (own.Width != Size || own.Height != Size + Rows || !game.Symbols.TryGetAddress("sFloorData", out uint table))
        {
            yield break;
        }

        for (uint n = 0; n < Challenges; n++)
        {
            var maze = TrainerHillFloorView.ElementAt(Guest.Memory.Read32(table + n * 4), floor).Map;
            ushort[] cells = [.. own.Cells];
            for (int i = 0; i < Size * Size; i++)
            {
                bool solid = (maze.CollisionData(i / Size) >> (Size - 1 - i % Size) & 1) != 0;
                cells[Rows * Size + i] = (ushort)((maze.MetatileData(i) + Primary) | (solid ? 0x400 : 0) | Level);
            }

            yield return cells;
        }
    }

    // The barriers on, the other way round and off, with each switch pressed (MauvilleGymPressSwitch, src/field_specials.c)
    private static IEnumerable<ushort[]> MauvilleGym(MapGrid own)
    {
        const int Floor = 0x21A, Raised = 0x205, Pressed = 0x206;
        (int X, int Y)[] switches = [(0, 15), (4, 12), (3, 9), (8, 9)];
        ushort[] turned = Turn(own.Cells, off: false);
        foreach (ushort[] cells in new[] { own.Cells, turned })
        {
            for (int n = -1; n < switches.Length; n++)
            {
                yield return Press(cells, i => i == n);
            }
        }

        yield return Press(Turn(own.Cells, off: true), _ => true);
        yield return Press(Turn(turned, off: true), _ => true);

        ushort[] Press(ushort[] cells, Func<int, bool> pressed) => MapChanges.Set(cells, own.Width,
            switches.Select((s, i) => new BlockChange(s.X, s.Y, (ushort)(pressed(i) ? Pressed : Raised), false)));

        ushort[] Turn(ushort[] cells, bool off)
        {
            ushort[] now = [.. cells];
            for (int z = 5; z < 17; z++)
            {
                for (int x = 0; x < 9; x++)
                {
                    int at = z * own.Width + x, block = now[at] & MapChanges.Block;
                    // The lit ones: barriers across from 0x220, and down from 0x240
                    bool lit = block is >= 0x220 and < 0x230 or 0x240 or 0x241 or 0x248 or 0x249 or 0x250;
                    int to = block == Floor && !off ? ((now[at - own.Width] & MapChanges.Block) == 0x240 ? 0x248 : 0x249) | Solid
                        : Beams.TryGetValue(block, out int other) && (lit || !off) ? other : -1;
                    if (to >= 0)
                    {
                        now[at] = (ushort)((now[at] & 0xF000) | to);
                    }
                }
            }

            return now;
        }
    }
}
