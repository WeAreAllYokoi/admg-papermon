// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace PapermonField;

/// <summary>A baked file: named blocks of bytes, compressed as one (builder/export.lua writes them).</summary>
internal sealed class BlockFile
{
    private readonly Dictionary<string, byte[]> _blocks = [];

    public BlockFile(string path) : this(File.OpenRead(path), path)
    {
    }

    /// <param name="packed">The file's bytes, which are read to their end and closed.</param>
    /// <param name="name">What to call the file when it's cut short.</param>
    public BlockFile(Stream packed, string name)
    {
        using var stream = new ZLibStream(packed, CompressionMode.Decompress);
        using var reader = new BinaryReader(new BufferedStream(stream, 1 << 16));
        var block = new byte[4];
        // One read can return less than it was asked for, where the stream's buffer ends
        while (reader.BaseStream.ReadAtLeast(block, 4, throwOnEndOfStream: false) == 4)
        {
            int length = checked((int)reader.ReadUInt32());
            byte[] bytes = reader.ReadBytes(length);
            _blocks[Encoding.ASCII.GetString(block)] = bytes.Length == length ? bytes : throw new InvalidDataException($"{name} ends early.");
        }
    }

    public BlockFile(IEnumerable<KeyValuePair<string, byte[]>> blocks) => _blocks = new(blocks);

    /// <summary>Writes it as the constructor reads it.</summary>
    public void Write(string path)
    {
        using var stream = new ZLibStream(File.Create(path), CompressionLevel.Optimal);
        using var writer = new BinaryWriter(stream);
        foreach (var (name, bytes) in _blocks)
        {
            writer.Write(Encoding.ASCII.GetBytes(name));
            writer.Write(bytes.Length);
            writer.Write(bytes);
        }
    }

    /// <summary>Another with the same blocks, which can let go of its own.</summary>
    public BlockFile Copy() => new(_blocks);

    public void Put(string name, byte[] bytes) => _blocks[name] = bytes;

    /// <summary>Lets go of blocks nothing needs any more.</summary>
    public void Drop(params ReadOnlySpan<string> names)
    {
        foreach (string name in names)
        {
            _blocks.Remove(name);
        }
    }

    public byte[] Bytes(string name) => _blocks.GetValueOrDefault(name) ?? [];

    public ReadOnlySpan<T> Values<T>(string name) where T : unmanaged => MemoryMarshal.Cast<byte, T>(Bytes(name));
}

internal sealed record ModelUse(string Name, int Count, float[] Bounds);

internal sealed record PairUse(string Name, int Count);

/// <summary>What a baked map says about itself.</summary>
internal sealed record FieldMeta
{
    public string Map { get; init; } = "";

    /// <summary>The map's own tileset pair.</summary>
    public string Primary { get; init; } = "";

    public int X0 { get; init; }
    public int Z0 { get; init; }
    public int X1 { get; init; }
    public int Z1 { get; init; }
    public int OriginX { get; init; }
    public int OriginZ { get; init; }
    public int Width { get; init; }
    public int Height { get; init; }
    public int MapType { get; init; }
    public bool Outdoor { get; init; }
    public bool Cave { get; init; }
    public bool Climb { get; init; }

    /// <summary>Whether a floor stands as much further south as it is high, and whoever is on it too.</summary>
    public bool SetBack { get; init; }
    public bool Office { get; init; }
    public bool Lit { get; init; }
    public bool Raised { get; init; }
    public float ContactHeight { get; init; }

    /// <summary>The height of the lowest rock, at or below the ground. Shadows are measured from it.</summary>
    public float Datum { get; init; }

    public float StreetDepth { get; init; }
    public float ViewDepth { get; init; }
    public int TextureWidth { get; init; }
    public int TextureHeight { get; init; }
    public ModelUse[] Models { get; init; } = [];
    public PairUse[] Pairs { get; init; } = [];
    public JsonElement? Water { get; init; }

    /// <summary>Where the builder's own pictures go on the sheet: left, top, width, height.</summary>
    public int[][] Pictures { get; init; } = [];

    /// <summary>How far down its cell a door stands.</summary>
    public float DoorFront { get; init; } = .946f;

    /// <summary>Cells of a narrow bridge, and how far back characters stand on each: x, z, distance.</summary>
    public float[][] Feet { get; init; } = [];

    /// <summary>Cells where whoever stands is drawn in front of what's south of them: x, z, and how many blocks high the rock is that they have
    /// to come in front of. Null, and not in the file, without any.</summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public float[][]? InFront { get; init; }

    /// <summary>Where the healing machine's tray and screen are: top left, top right, bottom right and bottom left.</summary>
    public Dictionary<string, float[][]> Anchors { get; init; } = [];
}

/// <summary>Where a character's feet are over a cell's two centre lines, in sixteenths of a cell, and what the cell is.</summary>
[Flags]
internal enum CellFlags : byte
{
    Void = 1, Overhead = 2, Obstacle = 4, Blocked = 8, Surf = 16, Spring = 32, Service = 64, Seat = 128,
}

/// <summary>One baked map.</summary>
internal sealed class Field
{
    private static readonly JsonSerializerOptions Names = new(JsonSerializerDefaults.Web);
    private readonly byte[] _cells;
    private readonly Dictionary<long, float[]> _heights = [];
    private readonly Dictionary<long, (float Prop, float Ledge)> _props = [];
    private readonly Dictionary<long, (float Plate, float[] Surface)> _ledges = [];
    private readonly Dictionary<long, float> _feet;
    private readonly Dictionary<long, float> _unders = [];

    public Field(string path) : this(new BlockFile(path))
    {
    }

    public Field(BlockFile file)
    {
        File = file;
        Meta = MetaOf(file);
        _cells = File.Bytes("CELL");
        _feet = Meta.Feet.ToDictionary(f => Key((int)f[0], (int)f[1]), f => f[2]);
        var high = File.Values<float>("HIGH");
        for (int i = 0; i < high.Length; i += 34)
        {
            _heights[Key((int)high[i], (int)high[i + 1])] = high.Slice(i + 2, 32).ToArray();
        }

        var unders = File.Values<float>("UNDR");
        for (int i = 0; i < unders.Length; i += 3)
        {
            _unders[Key((int)unders[i], (int)unders[i + 1])] = unders[i + 2];
        }

        var props = File.Values<float>("PROP");
        for (int i = 0; i < props.Length; i += 4)
        {
            _props[Key((int)props[i], (int)props[i + 1])] = (props[i + 2], props[i + 3]);
        }

        var ledges = File.Values<float>("LEDG");
        for (int i = 0; i < ledges.Length;)
        {
            int points = (int)ledges[i + 3];
            _ledges[Key((int)ledges[i], (int)ledges[i + 1])] = (ledges[i + 2], ledges.Slice(i + 4, points * 3).ToArray());
            i += 4 + points * 3;
        }
    }

    public static FieldMeta MetaOf(BlockFile file) =>
        JsonSerializer.Deserialize<FieldMeta>(file.Bytes("META"), Names) ?? throw new InvalidDataException("A built map has no description.");

    public static byte[] Describe(FieldMeta meta) => JsonSerializer.SerializeToUtf8Bytes(meta, Names);

    public BlockFile File { get; }

    public FieldMeta Meta { get; }

    /// <summary>
    /// Whether water at any height mirrors what's round it. Papermon mirrors at the ground's height only, and in Kanto that stays so.
    /// </summary>
    public bool MirrorsAnywhere => !Meta.Map.StartsWith("FR_", StringComparison.Ordinal);

    /// <summary>The middle of each cell with level water on it, and the water's height. Only a map whose shapes are still loaded can say.</summary>
    public (float X, float Z, float Y)[] Waters()
    {
        const int Size = 16, Kind = 8, Water = 2;
        var corners = File.Values<float>("VERT");
        var faces = File.Values<uint>("INDX");
        var found = new Dictionary<long, (float X, float Z, float Y)>();
        for (int i = 0; i + 2 < faces.Length; i += 3)
        {
            int a = (int)faces[i] * Size, b = (int)faces[i + 1] * Size, c = (int)faces[i + 2] * Size;
            float y = corners[a + 1];
            if (corners[a + Kind] == Water && MathF.Abs(corners[b + 1] - y) < .02f && MathF.Abs(corners[c + 1] - y) < .02f)
            {
                int x = (int)MathF.Floor((corners[a] + corners[b] + corners[c]) / 3), z = (int)MathF.Floor((corners[a + 2] + corners[b + 2] + corners[c + 2]) / 3);
                found[Key(x, z)] = (x + .5f, z + .5f, y);
            }
        }

        return [.. found.Values];
    }

    /// <summary>The waterfalls as the low view shows them, while it does. Render thread.</summary>
    public Falls? Upright { get; set; }

    // Where someone on an upright fall is: up the wall of water while they cross its last row, and how far they're held in front of it till then
    private (float Height, float South)? OnFall(float x, float z)
    {
        const float Reach = .8f, Front = .14f;
        int column = (int)MathF.Floor(x + .5f);
        if ((Upright?.At(column, (int)MathF.Floor(z)) ?? Upright?.At(column, (int)MathF.Ceiling(z))) is not { } fall)
        {
            return null;
        }

        float done = Math.Clamp((fall.End - z) / Reach, 0, 1), left = Math.Clamp((fall.End - z - Reach) / (1 - Reach), 0, 1);
        float held = MathF.Max(0, fall.End + Front - (z + .78f)) * (1 - left);
        return (fall.Low + (fall.High - fall.Low) * done * done * (3 - 2 * done), fall.End - z < 1 ? held : 0);
    }

    private static long Key(int x, int z) => ((long)z << 32) ^ (uint)x;

    public CellFlags Cell(int x, int z) =>
        x < Meta.X0 || x > Meta.X1 || z < Meta.Z0 || z > Meta.Z1 ? CellFlags.Void | CellFlags.Blocked
            : (CellFlags)_cells[(z - Meta.Z0) * (Meta.X1 - Meta.X0 + 1) + x - Meta.X0];

    public bool Ledge(int x, int z, out float plate, out float[] surface)
    {
        bool found = _ledges.TryGetValue(Key(x, z), out var ledge);
        (plate, surface) = found ? ledge : (0, []);
        return found;
    }

    /// <summary>How much further back a character stands on a narrow bridge, eased between its cells.</summary>
    public float FootOffset(float x, float z)
    {
        if (_feet.Count == 0)
        {
            return 0;
        }

        int i = (int)MathF.Floor(x), j = (int)MathF.Floor(z);
        float u = x - i, v = z - j;
        float Along(int column) => _feet.GetValueOrDefault(Key(column, j)) * (1 - v) + _feet.GetValueOrDefault(Key(column, j + 1)) * v;
        return Along(i) * (1 - u) + Along(i + 1) * u;
    }

    /// <summary>The ground under a character whose map position is (x, z), in cells: exact on whole pixels along either way.</summary>
    public float Surface(float x, float z)
    {
        if (Upright is not null && OnFall(x, z) is { } wet)
        {
            return wet.Height;
        }

        int i = (int)MathF.Floor(x), j = (int)MathF.Floor(z);
        if (!_heights.TryGetValue(Key(i, j), out var row))
        {
            return 0;
        }

        // Characters move along one way at a time; between pixels the two nearest are blended
        float u = (x - i) * 16, v = (z - j) * 16;
        return v > u ? Along(16, v, Key(i, j + 1), 16) : Along(0, u, Key(i + 1, j), 0);

        float Along(int start, float at, long next, int first)
        {
            int k = (int)at;
            float a = row[start + k];
            if (at == k)
            {
                return a;
            }

            float b = k < 15 ? row[start + k + 1] : _heights.TryGetValue(next, out var other) ? other[first] : 0;
            return a + (b - a) * (at - k);
        }
    }

    /// <summary>As <see cref="Surface(float, float)"/>, or the ground under a bridge for whoever is on the lower level.</summary>
    public float Surface(float x, float z, bool under)
    {
        if (!under || !IsBridge(x, z))
        {
            return Surface(x, z);
        }

        int i = (int)MathF.Floor(x), j = (int)MathF.Floor(z);
        float u = x - i, v = z - j, here = Below(i, j);
        return v > u ? here + (Below(i, j + 1) - here) * v : here + (Below(i + 1, j) - here) * u;

        float Below(int column, int row) => _unders.TryGetValue(Key(column, row), out float y) ? y : Surface(column, row);
    }

    /// <summary>Whether a bridge covers whoever stands under it at (x, z), head and all.</summary>
    public bool Covers(float x, float z)
    {
        if (_unders.Count == 0)
        {
            return false;
        }

        // Between two cells they're covered once both are, and the row north of them, where their head is
        for (int i = (int)MathF.Floor(x); i <= (int)MathF.Ceiling(x); i++)
        {
            for (int j = (int)MathF.Floor(z) - 1; j <= (int)MathF.Ceiling(z); j++)
            {
                if (!_unders.ContainsKey(Key(i, j)))
                {
                    return false;
                }
            }
        }

        return true;
    }

    /// <summary>Whether whoever is on the lower level at (x, z) is under a bridge or right behind one, which can then hide them.</summary>
    public bool IsBehindBridge(float x, float z)
    {
        const int Rows = 4;
        int j = (int)MathF.Floor(z);
        for (int i = (int)MathF.Floor(x); i <= (int)MathF.Ceiling(x); i++)
        {
            for (int row = j; _unders.Count > 0 && row <= j + Rows; row++)
            {
                if (_unders.ContainsKey(Key(i, row)))
                {
                    return true;
                }
            }
        }

        return false;
    }

    /// <summary>Whether a character at (x, z) is at least partly on a cell of a bridge that one can pass under.</summary>
    public bool IsBridge(float x, float z)
    {
        int i = (int)MathF.Floor(x), j = (int)MathF.Floor(z);
        return _unders.Count > 0 && (_unders.ContainsKey(Key(i, j)) || (x > i && _unders.ContainsKey(Key(i + 1, j))) || (z > j && _unders.ContainsKey(Key(i, j + 1))));
    }

    /// <summary>How much nearer to the camera a character at (x, z) is drawn than they stand, in cells, so that the rock south of them doesn't
    /// hide them, or 0.</summary>
    public float Ahead(float x, float z)
    {
        float high = 0;
        foreach (float[] cell in Meta.InFront ?? [])
        {
            if (MathF.Abs(cell[0] - x) < 1 && MathF.Abs(cell[1] - z) < 1)
            {
                high = MathF.Max(high, cell[2]);
            }
        }

        return high > 0 ? (high + .1f) / FieldCamera.FloorDepth : 0;
    }

    /// <summary>How much further south than its map position something at (x, z) stands, in cells.</summary>
    public float South(float x, float z) => (Meta.SetBack ? Surface(x, z) : 0) + (Upright is null ? 0 : OnFall(x, z)?.South ?? 0);

    /// <summary>As <see cref="Surface"/>, but on top of furniture or a counter a character stands inside.</summary>
    public float ActorSurface(float x, float z, bool under)
    {
        if (under && IsBridge(x, z))
        {
            return Surface(x, z, true);
        }

        int i = (int)MathF.Floor(x + .5f), j = (int)MathF.Floor(z + .5f);
        return _props.TryGetValue(Key(i, j), out var prop) && prop.Prop > -1e5f && Cell(i, j).HasFlag(CellFlags.Blocked)
            ? prop.Prop : Surface(x, z);
    }

    /// <summary>Where a thing stands in a cell: how high, and how much further down the cell when it's at the foot of a ledge.</summary>
    public (float Height, float Down) ObjectSurface(float x, float z, bool under)
    {
        if (under && IsBridge(x, z))
        {
            return (Surface(x, z, true), 0);
        }

        var (prop, ledge) = _props.GetValueOrDefault(Key((int)MathF.Floor(x + .5f), (int)MathF.Floor(z + .5f)), (-1e6f, 0));
        return (prop > -1e5f ? prop : Surface(x, z), ledge);
    }

    /// <summary>Where a door's picture goes: the height of its foot, how tall one block of it is, and how far down its cell it stands.</summary>
    public (float Foot, float Tall, float Front)? Door(int x, int z)
    {
        var doors = File.Values<float>("DOOR");
        for (int i = 0; i < doors.Length; i += 4)
        {
            if (doors[i] == x && doors[i + 1] == z)
            {
                return (doors[i + 2], doors[i + 3], Meta.DoorFront);
            }
        }

        return null;
    }

    /// <summary>Whether anything stands between a character whose feet are at (px, pz) and a low camera, which things further off and higher
    /// ground can hide them from. The picture itself shows whether they do.</summary>
    public bool HidesLow(float px, float pz)
    {
        const int Rows = 11;
        const float Head = .9f, Rise = .32f;
        int row = (int)MathF.Floor(pz), left = (int)MathF.Floor(px - 4), right = (int)MathF.Floor(px + 4);
        float feet = Surface(px - .5f, pz - .78f);
        for (int z = row; z <= row + Rows; z++)
        {
            for (int x = left; x <= right; x++)
            {
                var cell = Cell(x, z);
                bool isThing = !cell.HasFlag(CellFlags.Void) && (cell & (CellFlags.Obstacle | CellFlags.Blocked | CellFlags.Overhead)) != 0;
                if (isThing || Surface(x, z) > feet + Head * .3f + (z - pz) * Rise)
                {
                    return true;
                }
            }
        }

        return false;
    }

    /// <summary>Whether something stands in front of a character whose feet are at (px, pz), and whether it's overhead.</summary>
    public (bool Behind, bool Overhead) Hides(float px, float pz)
    {
        for (int z = (int)MathF.Floor(pz), end = z + 9; z <= end; z++)
        {
            for (int x = (int)MathF.Floor(px - .82f); x <= (int)MathF.Floor(px + .82f); x++)
            {
                var cell = Cell(x, z);
                if (cell.HasFlag(CellFlags.Void))
                {
                    continue;
                }

                if (cell.HasFlag(CellFlags.Overhead))
                {
                    return (true, true);
                }

                if (cell.HasFlag(CellFlags.Obstacle) || (z - pz < 3.65f && cell.HasFlag(CellFlags.Blocked)))
                {
                    return (true, false);
                }
            }
        }

        return (false, false);
    }
}
