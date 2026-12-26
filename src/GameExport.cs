// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Text;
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
    private readonly Dictionary<uint, string> _names = [];
    private readonly HashSet<uint> _johto = [];
    private readonly Lazy<MapVersions> _versions;
    private readonly Dictionary<string, string> _rooms = [];

    public GameExport(ExpansionGame game, Region region)
    {
        (_game, _region) = (game, region);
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
                _names[at] = name;
            }
        }
    }

    /// <summary>
    /// Whether the game has any map of the region, with all of its primary blocks. An SDK that takes Johto's tilesets for Emerald's reads
    /// only 512 of their 640.
    /// </summary>
    public bool CanBuild => MapsOf(_region).FirstOrDefault() is { } map && _game.Maps.ReadTilesets(map).Primary.Attributes.Length >= _region.PrimaryCount;

    /// <summary>The maps written, by the name the game window knows each by, with their neighbours.</summary>
    public Dictionary<string, FieldEntry> Index { get; } = [];

    /// <summary>The versions of each map that are built as well, by the map's file name.</summary>
    public Dictionary<string, List<MapVersion>> Versions { get; } = [];

    /// <summary>The maps that can change in more ways than <see cref="Versions"/> has.</summary>
    public IReadOnlyCollection<string> Limited => _versions.IsValueCreated ? _versions.Value.Limited : [];

    /// <summary>Writes maps.lua and the tile pictures of every map in the region.</summary>
    public void Write(string folder)
    {
        string atlas = Path.Combine(folder, "atlas");
        Directory.CreateDirectory(atlas);
        var maps = MapsOf(_region).ToArray();
        var names = maps.ToDictionary(m => m.Id.Value, EngineName);
        var pairs = new Dictionary<string, MapInfo>();
        var lua = new StringBuilder("return {");
        foreach (var map in maps)
        {
            string pair = PairName(map);
            pairs.TryAdd(pair, map);
            lua.Append(CultureInfo.InvariantCulture, $"[\"{names[map.Id.Value]}\"]=");
            Describe(lua, map, pair, names);
            lua.Append(",\n");
        }

        File.WriteAllText(Path.Combine(folder, "maps.lua"), lua.Append('}').ToString());

        // Johto's blocks take their shapes from FireRed's, and what a shape needs that the map has no block for is FireRed's own picture
        foreach (var map in _region == Region.Johto ? MapsOf(Region.Kanto) : [])
        {
            pairs.TryAdd(PairName(map), map);
        }

        foreach (var (pair, map) in pairs)
        {
            WriteAtlas(atlas, pair, map);
        }

        ObjectPictures.Write(_game, folder);
    }

    private IEnumerable<MapInfo> MapsOf(Region region) => _game.Maps.All.Where(m => m.Width > 0 && m.PrimaryTileset != 0 && m.SecondaryTileset != 0 &&
        region == (IsJohto(m) ? Region.Johto : m.IsFrlg ? Region.Kanto : Region.Hoenn));

    private bool IsJohto(MapInfo map) => _johto.Contains(map.PrimaryTileset);

    // A base map's name without what sets FireRed's or Johto's apart, or a mod's map by its number
    private string EngineName(MapInfo map)
    {
        string name = map.Name is { } known ? known.Replace("MAP_", "", StringComparison.Ordinal) : $"ADDED_{map.Id.Value:X}";
        string end = _region == Region.Johto ? "_HNS" : "_FRLG";
        return _region.Prefix + (name.EndsWith(end, StringComparison.Ordinal) ? name[..^end.Length] : name);
    }

    private string PairName(MapInfo map) => PairName(map.PrimaryTileset, map.SecondaryTileset);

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

    private void Describe(StringBuilder lua, MapInfo map, string pair, Dictionary<uint, string> names)
    {
        var layout = new MapLayoutView(map.LayoutAddress);
        var header = new MapHeaderView(map.HeaderAddress);
        var own = Grid(map);
        int borderWidth = layout.BorderWidth is > 0 and var w ? w : 2, borderHeight = layout.BorderHeight is > 0 and var h ? h : 2;
        lua.Append(CultureInfo.InvariantCulture, $"{{width={own.Width},height={own.Height},pair=\"{pair}\",mapType={map.MapType},")
            .Append(CultureInfo.InvariantCulture, $"borderWidth={borderWidth},borderHeight={borderHeight},border={{");
        for (uint i = 0; i < borderWidth * borderHeight; i++)
        {
            lua.Append(CultureInfo.InvariantCulture, $"{Guest.Memory.Read16(layout.Border + i * 2) & 0x3FF},");
        }

        lua.Append("},blocks={").AppendJoin(',', own.Cells).Append("},connections={");
        var beside = new List<string>();
        if (header.Connections != 0)
        {
            var connections = new MapConnectionsView(header.Connections);
            for (int i = 0; i < connections.Count; i++)
            {
                var connection = MapConnectionView.ElementAt(connections.Connections, i);
                string? way = connection.Direction switch { 1 => "south", 2 => "north", 3 => "west", 4 => "east", _ => null };
                if (way is not null && names.TryGetValue(connection.MapId, out string? to))
                {
                    lua.Append(CultureInfo.InvariantCulture, $"{{dir=\"{way}\",map=\"{to}\",offset={connection.Offset}}},");
                    beside.Add(to);
                }
            }
        }

        bool alone = beside.Count == 0;
        lua.Append("},warps={");
        if (header.Events != 0)
        {
            var events = new MapEventsView(header.Events);
            for (int i = 0; i < events.WarpCount; i++)
            {
                // Lua counts from 1, and a warp to nowhere in the region keeps its place in the list
                var warp = WarpEventView.ElementAt(events.Warps, i);
                string to = names.GetValueOrDefault(warp.MapId, "NOWHERE");
                lua.Append(CultureInfo.InvariantCulture, $"{{x={warp.X},y={warp.Y},destMap=\"{to}\",destWarp={warp.WarpId + 1}}},");
                if (to != "NOWHERE")
                {
                    beside.Add(to);
                }
            }
        }

        lua.Append("},versions={");
        string name = names[map.Id.Value];
        bool square = map.Name?.StartsWith("MAP_BATTLE_PYRAMID_SQUARE", StringComparison.Ordinal) == true;
        var (versions, pieces) = square ? MapVersions.Square(own) : _versions.Value.Of(map, own, TilesetName(map.PrimaryTileset), TilesetName(map.SecondaryTileset));
        // Rooms that are the same, such as the upper floors of most Pokémon Centers, share one map's pieces
        string room = $"{map.LayoutAddress} {map.MapType} {string.Join(',', pieces.Clusters.Keys)}";
        if (versions.Count > 0 && alone && !_rooms.TryAdd(room, name))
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

        lua.Append("}}");
        Versions[name] = versions;
        Index[WorldKey(map)] = new FieldEntry(name, [.. beside.Distinct()], pieces);
    }

    // A floor of the Battle Pyramid is 16 squares, which the game picks when the player gets there. The map has only one square's room, so
    // it's built with the size of the floor and one plain block all over, for the squares to go on.
    private MapGrid Grid(MapInfo map)
    {
        ushort[] cells = _game.Maps.ReadCells(map);
        if (map.Name != "MAP_BATTLE_FRONTIER_BATTLE_PYRAMID_FLOOR" || _game.Maps.All.FirstOrDefault(m => m.Name == "MAP_BATTLE_PYRAMID_SQUARE16") is not { } last)
        {
            return new MapGrid(map.Width, map.Height, cells);
        }

        int width = map.Width * FloorSquares, height = map.Height * FloorSquares;
        var floor = new ushort[width * height];
        Array.Fill(floor, _game.Maps.ReadCells(last)[0]);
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

    // As the game's scene source names worlds
    public static string WorldKey(MapInfo map) => "game:map/" + (map.Name is { } name
        ? name.Replace("MAP_", "", StringComparison.Ordinal).ToLowerInvariant() : $"added-{map.Id.Value:x}");

    private void WriteAtlas(string folder, string pair, MapInfo map)
    {
        // Johto's tilesets are divided as FireRed's are, but have Emerald's block attributes
        bool split = map.IsFrlg || IsJohto(map);
        var (first, second) = _game.Maps.ReadTilesets(map);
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
