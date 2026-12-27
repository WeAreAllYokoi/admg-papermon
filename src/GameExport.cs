// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using ADMG101.ModApi.Content;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;
using EmeraldExpansion.Sdk.Maps;

namespace PapermonField;

/// <summary>
/// Reads the maps and tilesets of the player's own game for Papermon's builders, which know FireRed's tilesets by where they are
/// in its ROM and its tiles by FireRed's behavior numbers. Read it on the game's thread; it runs no game code.
/// </summary>
internal sealed class GameExport
{
    // FireRed's tileset headers in the order its ROM has them, 24 bytes each
    private const uint FirstHeader = 0x082D4A94, HeaderSize = 24;

    private static readonly string[] Headers =
    [
        "General", "PalletTown", "ViridianCity", "PewterCity", "CeruleanCity", "LavenderTown", "VermilionCity", "CeladonCity", "FuchsiaCity",
        "CinnabarIsland", "IndigoPlateau", "SaffronCity", "Building", "Mart", "PokemonCenter", "Cave", "", "Museum", "CableClub", "BikeShop",
        "GenericBuilding1", "Lab", "FuchsiaGym", "ViridianGym", "HoennBuilding", "GameCorner", "PewterGym", "CeruleanGym", "VermilionGym",
        "CeladonGym", "SaffronGym", "CinnabarGym", "SSAnne", "", "ViridianForest", "UnusedGatehouse1", "RockTunnel", "DiglettsCave",
        "SeafoamIslands", "UnusedGatehouse2", "CeruleanCave", "DepartmentStore", "GenericBuilding2", "PowerPlant", "SeaCottage", "SilphCo",
        "UndergroundPath", "PokemonTower", "SafariZoneBuilding", "PokemonMansion", "RestaurantHotel", "School", "FanClubDaycare",
        "Condominiums", "BurgledHouse", "", "", "MtEmber", "BerryForest", "NavelRock", "TanobyRuins", "SeviiIslands123", "SeviiIslands45",
        "SeviiIslands67", "TrainerTower", "IslandHarbor", "PokemonLeague", "HallOfFame",
    ];

    // Pairs Papermon has its own names for
    private static readonly Dictionary<string, string> Named = new()
    {
        ["General PalletTown"] = "pallet_outdoor", ["General ViridianCity"] = "viridian_outdoor", ["General PewterCity"] = "pewter_outdoor",
        ["General SeviiIslands123"] = "sevii_outdoor", ["General IslandHarbor"] = "harbor", ["Building PokemonCenter"] = "network",
        ["Building GenericBuilding1"] = "player_house", ["Building Lab"] = "oak_lab", ["Building PewterGym"] = "pewter_gym",
        ["Building GenericBuilding2"] = "house",
    };

    // Expansion gave some of FireRed's tile behaviors other numbers, to fit them beside Emerald's: its number, then FireRed's
    private static readonly Dictionary<int, int> Behaviors = new()
    {
        [0x0F] = 0x66, [0x1D] = 0x84, [0x1E] = 0x87, [0x1F] = 0x88, [0x20] = 0x23, [0x23] = 0x20, [0x2C] = 0x11, [0x2D] = 0x1B, [0x4F] = 0x2A,
        [0x59] = 0x89, [0x5A] = 0x8A, [0x5B] = 0x8B, [0x5D] = 0x8D, [0x5E] = 0x8E, [0x5F] = 0x90, [0x70] = 0x71, [0xA1] = 0x91, [0xA2] = 0x92,
        [0xA3] = 0x93, [0xA4] = 0x94, [0xA5] = 0x95, [0xA6] = 0x96, [0xA7] = 0x97, [0xA8] = 0x98, [0xA9] = 0x99, [0xAA] = 0x9C, [0xAB] = 0x9D,
        [0xAC] = 0x9B, [0xAD] = 0x9E, [0xAE] = 0x9F, [0xC8] = 0xD0, [0xC9] = 0xD1, [0xCB] = 0xA2, [0xCC] = 0xA3, [0xE1] = 0x81, [0xE2] = 0x82,
        [0xE4] = 0x9A, [0xEB] = 0x6C, [0xEC] = 0x6D, [0xED] = 0x6E, [0xEE] = 0x6F,
    };

    // Blocks of cave sand, which Expansion made ordinary ground
    private static readonly Dictionary<string, int[]> Sand = new()
    {
        ["Cave"] = [120, 121, 124], ["DiglettsCave"] = [120, 121, 124], ["MtEmber"] = [120, 121, 124, 160, 162, 172, 173],
    };

    private const int SandBehavior = 0x2B, Columns = 32, Blocks = 1024;
    private readonly ExpansionGame _game;
    private readonly Region _region;
    private readonly GameMap[] _all;
    private readonly MapInfo[]? _headers;
    private readonly Dictionary<uint, string> _names = [];
    private readonly HashSet<uint> _johto = [];
    private readonly Dictionary<uint, GameMap> _maps;
    private readonly Dictionary<uint, string> _files;
    private readonly Lazy<MapVersions> _versions;
    private readonly Dictionary<string, string> _rooms = [];

    /// <param name="maps">The game's maps, as they were or as they are.</param>
    /// <param name="headers">The same maps as the game listed them, for maps as they were: it doesn't list one that a mod removed.</param>
    public GameExport(ExpansionGame game, Region region, GameMap[] maps, MapInfo[]? headers = null)
    {
        (_game, _region, _all, _headers) = (game, region, maps, headers);
        _versions = new Lazy<MapVersions>(() => new MapVersions(game, PairName));
        foreach (string header in Headers.Where(h => h.Length > 0 && region != Region.Hoenn))
        {
            foreach (string suffix in new[] { "", "_Frlg", "Frlg" })
            {
                // The plain name can be Emerald's own tileset, so a FireRed one of the same name wins
                if (game.Symbols.TryGetAddress("gTileset_" + header + suffix, out uint at))
                {
                    _names[at] = header;
                }
            }
        }

        foreach (var (symbol, name) in EmeraldTilesets.Names.Where(_ => region == Region.Hoenn))
        {
            if (game.Symbols.TryGetAddress("gTileset_" + symbol, out uint at))
            {
                _names[at] = name;
            }
        }

        foreach (var (symbol, name) in JohtoTilesets.Names)
        {
            if (game.Symbols.TryGetAddress("gTileset_" + symbol, out uint at))
            {
                _johto.Add(at);

                // Only Johto's builder knows them
                if (region == Region.Johto)
                {
                    _names[at] = name;
                }
            }
        }

        _maps = MapsOf(region).Where(m => m.Key is null || CanBuild(m)).ToDictionary(m => m.Id);
        _files = _maps.ToDictionary(m => m.Key, m => EngineName(m.Value));
    }

    /// <summary>The region's maps, by their numbers.</summary>
    public IReadOnlyDictionary<uint, GameMap> Maps => _maps;

    /// <summary>The name a map's files have.</summary>
    public string FileOf(GameMap map) => _files[map.Id];

    /// <summary>Whether the builders know the map's tilesets. A mod's own would be built from guesses.</summary>
    public bool CanBuild(GameMap map) => _names.ContainsKey(map.PrimaryTileset) && _names.ContainsKey(map.SecondaryTileset);

    /// <summary>
    /// Whether the game has any map of the region, with all of its primary blocks. An SDK that takes Johto's tilesets for Emerald's reads
    /// only 512 of their 640.
    /// </summary>
    public bool IsInGame => _maps.Values.FirstOrDefault() is { } map && ReadTilesets(map).First.Attributes.Length >= _region.PrimaryCount;

    /// <summary>The maps written, by the name the game window knows each by, with their neighbours.</summary>
    public Dictionary<string, FieldEntry> Index { get; } = [];

    /// <summary>The versions of each map that are built as well, by the map's file name.</summary>
    public Dictionary<string, List<MapVersion>> Versions { get; } = [];

    /// <summary>The maps that can change in more ways than <see cref="Versions"/> has.</summary>
    public IReadOnlyCollection<string> Limited => _versions.IsValueCreated ? _versions.Value.Limited : [];

    /// <summary>
    /// Writes maps.lua and the tile pictures of every map in the region. With <paramref name="only"/>, the builder builds those maps alone,
    /// and <paramref name="before"/> has the maps as they were, so that what goes by a map's size and squares stays in its place.
    /// </summary>
    public void Write(string folder, IReadOnlySet<uint>? only = null, IReadOnlyDictionary<uint, GameMap>? before = null)
    {
        string atlas = Path.Combine(folder, "atlas");
        Directory.CreateDirectory(atlas);
        var pairs = new Dictionary<string, GameMap>();
        var lua = new StringBuilder("return {");
        foreach (var map in _maps.Values)
        {
            pairs.TryAdd(PairName(map), map);
            string file = _files[map.Id];
            lua.Append(CultureInfo.InvariantCulture, $"[\"{file}\"]={{");
            if (only?.Contains(map.Id) == true)
            {
                lua.Append("build=true,");
            }

            if (before?.GetValueOrDefault(map.Id) is { } was)
            {
                DescribeMoves(lua, was, map);
            }
            else if (before is not null)
            {
                lua.Append("added=true,");
            }

            var (text, entry, versions) = Describe(map, isShared: only is null);
            lua.Append(text).Append("},\n");
            (Versions[file], Index[WorldKey(map)]) = (versions, entry);
        }

        File.WriteAllText(Path.Combine(folder, "maps.lua"), lua.Append('}').ToString());

        // Johto's blocks take their shapes from FireRed's, and what a shape needs that the map has no block for is FireRed's own picture
        foreach (var map in _region == Region.Johto ? MapsOf(Region.Kanto).Where(m => m.Key is null) : [])
        {
            pairs.TryAdd(PairName(map), map);
        }

        foreach (var (pair, map) in pairs)
        {
            WriteAtlas(atlas, pair, map);
        }

        if (only is null)
        {
            ObjectPictures.Write(_game, folder);
        }
    }

    private IEnumerable<GameMap> MapsOf(Region region) => _all.Where(m => m.Width > 0 && m.PrimaryTileset != 0 && m.SecondaryTileset != 0 &&
        region == (IsJohto(m) ? Region.Johto : m.IsFrlg ? Region.Kanto : Region.Hoenn));

    private bool IsJohto(GameMap map) => _johto.Contains(map.PrimaryTileset);

    // The size and connections a map had, and where each of its squares was, when a mod changed them
    private void DescribeMoves(StringBuilder lua, GameMap was, GameMap map)
    {
        if (was.Width != map.Width || was.Height != map.Height || !Connections(was).SequenceEqual(Connections(map)))
        {
            lua.Append(CultureInfo.InvariantCulture, $"first={{width={was.Width},height={was.Height},connections={{");
            DescribeConnections(lua, was);
            lua.Append("}},");
        }

        var (old, now) = (new MapGrid(was.Width, was.Height, was.ReadCells()), new MapGrid(map.Width, map.Height, map.ReadCells()));
        if (old.Width == now.Width && old.Height == now.Height && old.Cells.AsSpan().SequenceEqual(now.Cells))
        {
            return;
        }

        // Lua counts from 1
        int[] from = MovedSquares.Find(old, now);
        lua.Append(CultureInfo.InvariantCulture, $"was={old.Width},from={{").AppendJoin(',', from.Select(i => i + 1)).Append("},changed={");

        // The squares with another block than the one they came from
        lua.AppendJoin(',', Enumerable.Range(0, from.Length).Where(i => from[i] < 0 || (old.Cells[from[i]] & 0x3FF) != (now.Cells[i] & 0x3FF)).Select(i => $"[{i + 1}]=true")).Append("},");
    }

    /// <summary>
    /// What a map's build is made of: the map itself, and what the maps around it show at its edges. While it's the same, so is
    /// the build.
    /// </summary>
    public string KeyOf(GameMap map)
    {
        var text = new StringBuilder(Describe(map, isShared: false).Lua);
        foreach (var (beside, left, top) in Around(map))
        {
            text.Append(CultureInfo.InvariantCulture, $"\n{_files[beside.Id]} {left},{top} {beside.Width},{beside.Height} {PairName(beside)} {beside.MapType} ");
            DescribeBorder(text, beside);
            ushort[] cells = beside.ReadCells();

            // Kanto's builder works out the heights of a whole map to line them up with the next one's
            int reach = _region.Frlg ? int.MaxValue / 2 : Reach;
            for (int z = Math.Max(0, -reach - top); z < Math.Min(beside.Height, map.Height + reach - top); z++)
            {
                for (int x = Math.Max(0, -reach - left); x < Math.Min(beside.Width, map.Width + reach - left); x++)
                {
                    text.Append(CultureInfo.InvariantCulture, $"{cells[z * beside.Width + x]},");
                }
            }

            text.AppendJoin(' ', Warps(beside).Where(w => IsWithin(Reach, map, left + w.X, top + w.Z, 1, 1)).Select(w => $"{w.X},{w.Z}"));
        }

        foreach (var beyond in Beyond(map))
        {
            text.Append(CultureInfo.InvariantCulture, $"\n{_files[beyond.Id]} {beyond.MapType} ").AppendJoin(' ', Warps(beyond).Select(w => $"{w.X},{w.Z},{_files.GetValueOrDefault(w.Map)},{w.Warp}"));
            if (beyond.MapType <= LastOutdoor)
            {
                text.Append(CultureInfo.InvariantCulture, $" {beyond.Width},{beyond.Height} {PairName(beyond)} ");
                DescribeBorder(text, beyond);
                text.AppendJoin(',', beyond.ReadCells());
            }
        }

        return Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(text.ToString())))[..16];
    }

    // How far past a map's edge the builders draw the maps around it, and then look for what a shape there goes on to (builder/export.lua, bake.lua)
    private const int Reach = 32 + 8;

    // Beside no map, the builders draw the border of the nearest one. That one can be as far from there as the map itself is, which past a
    // corner is 57 squares.
    private const int BorderReach = Reach + 57;

    // Kanto's builder passes heights on between maps this many connections away, however far that is (third_party/papermon/routelevels.lua)
    private const int LevelHops = 2;

    // The rooms that Kanto's builder draws a city below, by their files, and the city (`overlooks` in third_party/papermon/grid.lua)
    private static readonly string[] Overlooks = ["FR_CELADON_CITY_CONDOMINIUMS_ROOF", "FR_CELADON_CITY_DEPARTMENT_STORE_ROOF"];
    private const string Overlooked = "FR_CELADON_CITY";

    // The map types up to this one are outdoors for the builders (third_party/papermon/gates.lua)
    private const int LastOutdoor = 3;

    // The builders also look at every map this many connections away (builder/hoenn.lua, bake.lua)
    private int Hops => _region.Frlg ? 4 : 2;

    private static bool IsWithin(int reach, GameMap map, int left, int top, int width, int height) =>
        left + width > -reach && top + height > -reach && left < map.Width + reach && top < map.Height + reach;

    /// <summary>The other maps that decide how a map looks. One can be there twice.</summary>
    public IEnumerable<GameMap> Shown(GameMap map)
    {
        var shown = Around(map).Select(m => m.Map).Concat(Beyond(map));
        return map.Name == PyramidFloor && LastSquare is { } square ? shown.Append(square) : shown;
    }

    // Kanto's builder also draws the outdoor map on the other side of a gatehouse, and one that a warp leads to directly (`Gates.extend` in
    // third_party/papermon/gates.lua). These are all the maps it looks at for that, with the rooms between, whether or not it draws them.
    private IEnumerable<GameMap> Beyond(GameMap map)
    {
        if (Overlooks.Contains(_files[map.Id]))
        {
            return _maps.Values.Where(m => _files[m.Id] == Overlooked);
        }

        if (!_region.Frlg || map.MapType > LastOutdoor)
        {
            return [];
        }

        var rooms = Leads(map).ToArray();
        return rooms.Concat(rooms.Where(r => r.MapType > LastOutdoor).SelectMany(Leads).Where(m => m.MapType <= LastOutdoor)).Where(m => m.Id != map.Id).DistinctBy(m => m.Id);

        IEnumerable<GameMap> Leads(GameMap from) => Warps(from).Select(w => _maps.GetValueOrDefault(w.Map)).OfType<GameMap>();
    }

    /// <summary>The maps joined to a map that decide what shows at its edges, and where each one's corner is from its own.</summary>
    public List<(GameMap Map, int Left, int Top)> Around(GameMap map)
    {
        // The same walk as `computeWorld` in builder/host.lua
        var found = new List<(GameMap Map, int Left, int Top)>();
        var seen = new HashSet<uint> { map.Id };
        var next = new Queue<(GameMap Map, int Left, int Top, int Hops)>([(map, 0, 0, 0)]);
        while (next.TryDequeue(out var from))
        {
            var (at, left, top, hops) = from;
            foreach (var (way, offset, id) in Connections(at))
            {
                if (!_maps.TryGetValue(id, out var to))
                {
                    continue;
                }

                int x = left + way switch { "west" => -to.Width, "east" => at.Width, _ => offset }, z = top + way switch { "north" => -to.Height, "south" => at.Height, _ => offset };
                bool isNear = IsWithin(Reach, map, x, z, to.Width, to.Height);
                if ((!isNear && hops + 1 > Hops) || !seen.Add(id))
                {
                    continue;
                }

                if (IsWithin(BorderReach, map, x, z, to.Width, to.Height) || (_region.Frlg && hops + 1 <= LevelHops))
                {
                    found.Add((to, x, z));
                }

                if (isNear || hops + 1 < Hops)
                {
                    next.Enqueue((to, x, z, hops + 1));
                }
            }
        }

        return found;
    }

    private static IEnumerable<(string Way, int Offset, uint Map)> Connections(GameMap map)
    {
        var list = map.Connections == 0 ? default : new MapConnectionsView(map.Connections);
        for (int i = 0; map.Connections != 0 && i < list.Count; i++)
        {
            var connection = MapConnectionView.ElementAt(list.Connections, i);
            string? way = connection.Direction switch { 1 => "south", 2 => "north", 3 => "west", 4 => "east", _ => null };
            if (way is not null)
            {
                yield return (way, connection.Offset, connection.MapId);
            }
        }
    }

    private static IEnumerable<(int X, int Z, uint Map, int Warp)> Warps(GameMap map)
    {
        var events = map.Events == 0 ? default : new MapEventsView(map.Events);
        for (int i = 0; map.Events != 0 && i < events.WarpCount; i++)
        {
            var warp = WarpEventView.ElementAt(events.Warps, i);
            yield return (warp.X, warp.Y, warp.MapId, warp.WarpId);
        }
    }

    // A base map's name without what sets FireRed's or Johto's apart, or a mod's name for its map
    private string EngineName(GameMap map)
    {
        string name = map.Name is { } known ? known.Replace("MAP_", "", StringComparison.Ordinal) : AddedName($"{map.Key?.ModId}:{map.Key?.Name}");
        string end = _region == Region.Johto ? "_HNS" : "_FRLG";
        return _region.Prefix + (name.EndsWith(end, StringComparison.Ordinal) ? name[..^end.Length] : name);
    }

    // Two names can differ only in what a file's name can't have, so it ends in a hash of the whole name
    private static string AddedName(string key) => $"ADDED_{string.Concat(key.Select(c => char.IsAsciiLetterOrDigit(c) ? c : '_'))}_{Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(key)))[..8]}";

    private string PairName(GameMap map) => PairName(map.PrimaryTileset, map.SecondaryTileset);

    /// <summary>The name of two tilesets together, as the built maps have it.</summary>
    public string PairName(uint primary, uint secondary)
    {
        string first = TilesetName(primary), second = TilesetName(secondary);
        return Named.GetValueOrDefault(first + " " + second) ?? Label(first) + "__" + Label(second);
    }

    private string TilesetName(uint address) => _names.GetValueOrDefault(address) ?? $"tileset_{address:x8}";

    private static string Label(string name)
    {
        int at = Array.IndexOf(Headers, name);
        return name is "General" or "Building" ? name.ToLowerInvariant() : at < 0 ? name : $"rom_{FirstHeader + (uint)at * HeaderSize:x8}";
    }

    private static void DescribeBorder(StringBuilder lua, GameMap map)
    {
        var layout = new MapLayoutView(map.LayoutAddress);
        int width = layout.BorderWidth is > 0 and var w ? w : 2, height = layout.BorderHeight is > 0 and var h ? h : 2;
        lua.Append(CultureInfo.InvariantCulture, $"borderWidth={width},borderHeight={height},border={{");
        for (uint i = 0; i < width * height; i++)
        {
            lua.Append(CultureInfo.InvariantCulture, $"{Guest.Memory.Read16(layout.Border + i * 2) & 0x3FF},");
        }

        lua.Append("},");
    }

    // Returns the files of the maps it's connected to
    private List<string> DescribeConnections(StringBuilder lua, GameMap map)
    {
        var beside = new List<string>();
        foreach (var (way, offset, id) in Connections(map))
        {
            if (_files.TryGetValue(id, out string? to))
            {
                lua.Append(CultureInfo.InvariantCulture, $"{{dir=\"{way}\",map=\"{to}\",offset={offset}}},");
                beside.Add(to);
            }
        }

        return beside;
    }

    // Rooms that are the same share one map's pieces when `isShared`
    private (string Lua, FieldEntry Entry, List<MapVersion> Versions) Describe(GameMap map, bool isShared)
    {
        var lua = new StringBuilder();
        var own = Grid(map);
        lua.Append(CultureInfo.InvariantCulture, $"width={own.Width},height={own.Height},pair=\"{PairName(map)}\",mapType={map.MapType},");
        DescribeBorder(lua, map);
        lua.Append("blocks={").AppendJoin(',', own.Cells).Append("},connections={");
        var beside = DescribeConnections(lua, map);

        bool alone = beside.Count == 0;
        lua.Append("},warps={");
        foreach (var (x, z, id, warp) in Warps(map))
        {
            // Lua counts from 1, and a warp to nowhere in the region keeps its place in the list
            string to = _files.GetValueOrDefault(id, "NOWHERE");
            lua.Append(CultureInfo.InvariantCulture, $"{{x={x},y={z},destMap=\"{to}\",destWarp={warp + 1}}},");
            if (to != "NOWHERE")
            {
                beside.Add(to);
            }
        }

        lua.Append("},versions={");
        string name = _files[map.Id];
        bool square = map.Name?.StartsWith("MAP_BATTLE_PYRAMID_SQUARE", StringComparison.Ordinal) == true;
        var (versions, pieces) = square ? MapVersions.Square(own) : _versions.Value.Of(map, own, TilesetName(map.PrimaryTileset), TilesetName(map.SecondaryTileset));
        // Rooms that are the same, such as the upper floors of most Pokémon Centers, share one map's pieces
        string room = $"{map.LayoutAddress} {map.MapType} {string.Join(',', pieces.Clusters.Keys)}";
        if (isShared && versions.Count > 0 && alone && !_rooms.TryAdd(room, name))
        {
            (versions, pieces) = ([], pieces with { From = _rooms[room] });
        }

        foreach (var version in versions)
        {
            // Lua counts from 1
            lua.Append("{blocks={");
            foreach (var (at, block) in version.Changed.OrderBy(c => c.Key))
            {
                lua.Append(CultureInfo.InvariantCulture, $"[{at + 1}]={block},");
            }

            lua.Append('}').Append(version.Pair is null ? "" : $",pair=\"{version.Pair}\"").Append("},");
        }

        lua.Append('}');
        return (lua.ToString(), new FieldEntry(name, [.. beside.Distinct()], pieces), versions);
    }

    private const string PyramidFloor = "MAP_BATTLE_FRONTIER_BATTLE_PYRAMID_FLOOR";
    private GameMap? LastSquare => _all.FirstOrDefault(m => m.Name == "MAP_BATTLE_PYRAMID_SQUARE16");

    // A floor of the Battle Pyramid is 16 squares, which the game picks when the player gets there. The map has only one square's room, so
    // it's built with the size of the floor and one plain block all over, for the squares to go on.
    private MapGrid Grid(GameMap map)
    {
        ushort[] cells = map.ReadCells();
        if (map.Name != PyramidFloor || LastSquare is not { } last)
        {
            return new MapGrid(map.Width, map.Height, cells);
        }

        int width = map.Width * FloorSquares, height = map.Height * FloorSquares;
        var floor = new ushort[width * height];
        Array.Fill(floor, last.ReadCells()[0]);
        return new MapGrid(width, height, floor);
    }

    /// <summary>How many squares a floor of the Battle Pyramid has each way.</summary>
    public const int FloorSquares = 4;

    // The walls of some of Emerald's rooms have one to four rows of the dark above the room painted over their light edge.
    // The edge goes up to the top of the wall here.
    private static void ClearDark(byte[] under, byte[] over, int first)
    {
        const int Row = 32 * 16 * 4, Most = 4;
        for (int block = first; block < Blocks; block++)
        {
            int start = block / 32 * 16 * Row + block % 32 * 64;
            // Where all of the lower layer is dark, the wall is on the upper one
            int dark = Rows(under, start);
            var art = under;
            if (dark > Most)
            {
                (art, dark) = (over, Rows(over, start));
            }

            if (dark == 0)
            {
                BesidePost(under, start);
            }
            else if (dark <= Most)
            {
                // Some edges have an outline first
                int outline = start + dark * Row;
                dark += art[outline] + art[outline + 1] + art[outline + 2] < 330 ? 1 : 0;
                for (int row = 0; row < dark; row++)
                {
                    art.AsSpan(start + dark * Row, 64).CopyTo(art.AsSpan(start + row * Row));
                }
            }
        }

        // A corner post goes up to the top of its block, and only the wall beside it has the dark row, with an outline under it
        static void BesidePost(byte[] art, int start)
        {
            var row = art.AsSpan(start, 64);
            int black = 0;
            for (int x = 0; x < 64; x += 4)
            {
                black += (row[x] | row[x + 1] | row[x + 2]) == 0 ? 1 : 0;
            }

            for (int x = 0; x < 64 && black >= 8; x += 4)
            {
                if ((row[x] | row[x + 1] | row[x + 2]) == 0)
                {
                    var edge = art.AsSpan(start + 2 * Row + x, 4);
                    edge.CopyTo(row[x..]);
                    edge.CopyTo(art.AsSpan(start + Row + x));
                }
            }
        }

        // How many rows from the top are black or empty, up to one more than are looked for
        static int Rows(byte[] art, int start)
        {
            int rows = 0;
            while (rows <= Most && IsDark(art.AsSpan(start + rows * Row, 64)))
            {
                rows++;
            }

            return rows;
        }

        static bool IsDark(ReadOnlySpan<byte> row)
        {
            for (int x = 0; x < row.Length; x += 4)
            {
                if ((row[x] | row[x + 1] | row[x + 2]) != 0)
                {
                    return false;
                }
            }

            return true;
        }
    }

    /// <summary>The start of the game's own maps' names in <see cref="WorldKey(string?, ContentKey?)"/>.</summary>
    public const string OwnWorlds = "game:map/";

    /// <summary>A map as the game's scene source names worlds.</summary>
    public static string WorldKey(string? name, ContentKey? key) => key is { } added
        ? $"{added.ModId.ToLowerInvariant()}:{added.Name}" : OwnWorlds + name?.Replace("MAP_", "", StringComparison.Ordinal).ToLowerInvariant();

    private static string WorldKey(GameMap map) => WorldKey(map.Name, map.Key);

    // The tilesets of a map that a mod removed are read by its header, which is still there
    private (TilesetArt First, TilesetArt Second) ReadTilesets(GameMap map)
    {
        var (first, second) = (Having(m => m.PrimaryTileset == map.PrimaryTileset), Having(m => m.SecondaryTileset == map.SecondaryTileset));
        return (_game.Maps.ReadTilesets(first).Primary, _game.Maps.ReadTilesets(second).Secondary);

        MapInfo Having(Func<MapInfo, bool> tileset) => (_headers ?? _game.Maps.All).FirstOrDefault(m => m.IsFrlg == map.IsFrlg && tileset(m))
            ?? throw new InvalidOperationException($"no map has the tilesets of {_files[map.Id]} any more");
    }

    private void WriteAtlas(string folder, string pair, GameMap map)
    {
        var (first, second) = ReadTilesets(map);
        // Johto's tilesets are divided as FireRed's are, but have Emerald's block attributes
        bool split = map.IsFrlg || IsJohto(map);
        int count = TilesetSheet.PrimaryCount(split), palettes = TilesetSheet.PrimaryPalettes(split);
        string firstName = TilesetName(map.PrimaryTileset), secondName = TilesetName(map.SecondaryTileset);
        var under = new byte[Blocks * 1024];
        var over = new byte[Blocks * 1024];
        var behaviors = new int[Blocks];
        for (int block = 0; block < Blocks; block++)
        {
            bool primary = block < count;
            var (art, index) = primary ? (first, block) : (second, block - count);
            uint attributes = art.Attributes[index];
            int layer = (int)(map.IsFrlg ? attributes >> 29 & 3 : attributes >> 12 & 15);
            behaviors[block] = Behavior((int)(map.IsFrlg ? attributes & 0x1FF : attributes & 0xFF), primary ? firstName : secondName, index);
            for (int part = 0; part < 8; part++)
            {
                DrawQuarter(part >= 4 && layer != 1 ? over : under, block, part, art.Blocks[index * 8 + part], first, second, count, palettes);
            }
        }

        if (pair is "building__generic_building" or "building__contest" or "general__bike_shop")
        {
            ClearDark(under, over, count);
        }

        // What repainting a block takes while the game runs: the tiles as the game first loads them, and how blocks are put together
        using (var live = new BinaryWriter(File.Create(Path.Combine(folder, pair + ".live"))))
        {
            var tiles = new byte[Blocks * 32];
            first.Tiles.AsSpan(0, Math.Min(first.Tiles.Length, count * 32)).CopyTo(tiles);
            second.Tiles.AsSpan(0, Math.Min(second.Tiles.Length, (Blocks - count) * 32)).CopyTo(tiles.AsSpan(count * 32));
            live.Write(tiles);
            for (int block = 0; block < Blocks; block++)
            {
                var (art, index) = block < count ? (first, block) : (second, block - count);
                for (int part = 0; part < 8; part++)
                {
                    live.Write(art.Blocks[index * 8 + part]);
                }
            }

            for (int colour = 0; colour < 256; colour++)
            {
                live.Write(colour >= 13 * 16 ? (ushort)0 : (colour / 16 < palettes ? first : second).Palettes[colour]);
            }
        }

        File.WriteAllBytes(Path.Combine(folder, pair + ".under"), under);
        File.WriteAllBytes(Path.Combine(folder, pair + ".over"), over);
        var lua = new StringBuilder("return {cols=32,rows=32,mids={").AppendJoin(',', Enumerable.Range(0, Blocks)).Append("},behaviors={");
        for (int block = 0; block < Blocks; block++)
        {
            lua.Append(CultureInfo.InvariantCulture, $"[{block}]={behaviors[block]},");
        }

        File.WriteAllText(Path.Combine(folder, pair + ".lua"), lua.Append("}}").ToString());
    }

    private int Behavior(int value, string tileset, int index)
    {
        if (_region == Region.Hoenn)
        {
            return value;
        }

        if (value == 0 && Sand.TryGetValue(tileset, out int[]? sand) && sand.Contains(index))
        {
            return SandBehavior;
        }

        return tileset == "HoennBuilding" && value == 0xE1 ? value : Behaviors.GetValueOrDefault(value, value);
    }

    // One 8 by 8 quarter of a block's lower (parts 0 to 3) or upper half
    private static void DrawQuarter(byte[] sheet, int block, int part, int entry, TilesetArt first, TilesetArt second, int count, int palettes)
    {
        int tile = entry & 0x3FF, bank = entry >> 12;
        byte[] tiles = tile < count ? first.Tiles : second.Tiles;
        int at = (tile < count ? tile : tile - count) * 32;
        int left = block % Columns * 16 + part % 2 * 8, top = block / Columns * 16 + part % 4 / 2 * 8;
        for (int y = 0; y < 8; y++)
        {
            for (int x = 0; x < 8; x++)
            {
                int px = (entry & 0x400) != 0 ? 7 - x : x, py = (entry & 0x800) != 0 ? 7 - y : y, from = at + py * 4 + px / 2;
                int ink = from < tiles.Length ? tiles[from] >> px % 2 * 4 & 15 : 0;
                if (ink == 0 && part >= 4)
                {
                    continue;
                }

                // The lower half's empty pixels show the first colour of all
                int colour = ink == 0 ? first.Palettes[0] : bank < 13 ? (bank < palettes ? first : second).Palettes[bank * 16 + ink] : 0;
                int to = ((top + y) * Columns * 16 + left + x) * 4;
                (sheet[to], sheet[to + 1], sheet[to + 2], sheet[to + 3]) = (Widen(colour), Widen(colour >> 5), Widen(colour >> 10), 255);
            }
        }
    }

    private static byte Widen(int channel) => (byte)(((channel & 31) * 255 + 15) / 31);
}
