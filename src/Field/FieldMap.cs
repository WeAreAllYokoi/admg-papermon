// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
// The sheet, contact shadows and lights are ported from grid.lua.

using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using Godot;

namespace PapermonField;

/// <summary>A tileset pair's pictures: each metatile's part under characters and its part over them, 16 pixels square, as RGBA.</summary>
internal sealed record TileAtlas(int Columns, int Rows, byte[] Under, byte[] Over)
{
    /// <summary>What repainting its blocks takes, when the atlas comes from a running game.</summary>
    public LiveArt? Live { get; init; }
}

/// <summary>A map as it's drawn: made ready on any thread, then put on the graphics card in one step.</summary>
internal sealed class FieldMap : IDisposable
{
    private sealed record Placed(string Model, int Count, byte[] Rows);

    private static readonly byte[] Soft = SoftStamp();
    // The pairs with names of their own; the others are named after their two tilesets
    private static readonly HashSet<string> OnBuilding = ["network", "player_house", "oak_lab", "pewter_gym", "house"];

    private readonly byte[] _sheet, _contact;
    private readonly Dictionary<string, TileAtlas> _art = [];
    private byte[]? _repainted;
    private ushort[]? _inks;
    private Target? _texture, _shade;

    // What Recolour shows in place of the tileset's own colours, over whatever Repaint paints
    private IReadOnlyDictionary<uint, uint>? _swaps;
    private readonly Lock _painting = new();
    private readonly byte[]? _glow;
    private readonly List<Placed> _placed = [];
    private readonly List<(GpuMesh Mesh, Rid Rows)> _made = [];
    private readonly ConcurrentDictionary<string, Lazy<BlockFile>> _models;
    private Gpu? _gpu;
    private IEnumerator<int>? _upload;
    private Rid _solid, _glass, _rest, _restArray;
    private readonly byte[]? _hills;

    public FieldMap(string folder, string map, Func<string, TileAtlas> atlas, ConcurrentDictionary<string, Lazy<BlockFile>> models)
        : this(folder, new Field(Path.Combine(folder, map + ".field")), atlas, models)
    {
    }

    public FieldMap(string folder, Field field, Func<string, TileAtlas> atlas, ConcurrentDictionary<string, Lazy<BlockFile>> models)
        : this(field, atlas, models, name => new BlockFile(Path.Combine(folder, "models", name + ".model")))
    {
    }

    /// <param name="read">Reads a shape that <paramref name="models"/> doesn't have yet, by its name.</param>
    public FieldMap(Field field, Func<string, TileAtlas> atlas, ConcurrentDictionary<string, Lazy<BlockFile>> models, Func<string, BlockFile> read)
    {
        Field = field;
        _models = models;
        _sheet = Sheet(atlas);
        Waters = field.MirrorsAnywhere ? field.Waters() : [];
        var meta = Field.Meta;
        int w = meta.X1 - meta.X0 + 1, h = meta.Z1 - meta.Z0 + 1;
        _contact = new byte[w * 12 * h * 12 * 4];
        for (int i = 0; i < _contact.Length; i += 4)
        {
            (_contact[i], _contact[i + 1], _contact[i + 2], _contact[i + 3]) = (255, 255, 0, 255);
        }

        // Red keeps what light reaches the ground; green and blue, the same for what stands above it, and how high that is
        Stamp(_contact, w * 12, h * 12, Field.File.Values<float>("CONT"), 1, add: false);
        Stamp(_contact, w * 12, h * 12, Field.File.Values<float>("RAIS"), 6, add: false);
        if (meta.Lit)
        {
            _glow = new byte[w * 6 * h * 6 * 4];
            for (int i = 3; i < _glow.Length; i += 4)
            {
                _glow[i] = 255;
            }

            Stamp(_glow, w * 6, h * 6, Field.File.Values<float>("GLOW"), 7, add: true);
        }

        Rim = meta.Outdoor ? RimColour() : default;
        Falls = Falls.Of(Field.File.Values<float>("VERT"), Field.File.Values<uint>("INDX"), Split().Solid);
        _hills = LowView.Shows(meta, FieldView.Behind)
            ? Hills.Of(Field.File.Values<float>("VERT"), Field.File.Values<uint>("INDX"), meta.X0, meta.Z0, w, h) : null;
        var rows = Field.File.Bytes("INST");
        int at = 0;
        foreach (var use in meta.Models)
        {
            int size = use.Count * Gpu.InstanceBytes;
            _placed.Add(new Placed(use.Name, use.Count, rows[at..(at + size)]));
            at += size;
            ReadShape(models, use.Name, read);
        }
    }

    // Maps with the same shape share it, whichever mod it came from. Where one mod's copy can't be read, the next map reads its own.
    private static void ReadShape(ConcurrentDictionary<string, Lazy<BlockFile>> models, string name, Func<string, BlockFile> read)
    {
        var own = new Lazy<BlockFile>(() => read(name));
        while (true)
        {
            var kept = models.GetOrAdd(name, own);
            try
            {
                _ = kept.Value;
                return;
            }
            catch (Exception) when (kept != own)
            {
                models.TryRemove(new KeyValuePair<string, Lazy<BlockFile>>(name, kept));
            }
        }
    }

    public Field Field { get; }

    /// <summary>Where the map has level water, and how high it is. Empty where the water only mirrors at the ground's height.</summary>
    public (float X, float Z, float Y)[] Waters { get; }

    /// <summary>What its mod moves about it, if another mod brought the map.</summary>
    public IReadOnlyList<MovingThing> Things { get; init; } = [];

    /// <summary>What the game had changed on the map when it was made, or nothing for the map as it is by itself.</summary>
    public string Signature { get; init; } = "";

    public GpuMesh Mesh { get; private set; } = new();

    public Target Texture => _texture ?? throw NotUploaded();

    public Target Contact => _shade ?? throw NotUploaded();

    public Target? Glow { get; private set; }

    public Target? Shore { get; private set; }

    /// <summary>What the low view has in place of <see cref="Shore"/>, or null when that's the same.</summary>
    public Target? LowShore { get; private set; }

    /// <summary>How high the ground lies on each cell (<see cref="Hills"/>), or null where the low view isn't shown.</summary>
    public Target? Ground { get; private set; }

    public Rid Solid => _solid;

    /// <summary>What the low view draws in place of <see cref="Solid"/>: the map without its sloping waterfalls, and those upright. Null without any.</summary>
    public (Rid Others, GpuMesh Upright)? Low { get; private set; }

    /// <summary>The colour of the ground along the map's outer rim, for what the low view sees past it.</summary>
    public (float R, float G, float B) Rim { get; }

    /// <summary>The waterfalls as the low view shows them, or null without any.</summary>
    public Falls? Falls { get; private set; }

    public Rid? Glass => _glass.IsValid ? _glass : null;

    public List<(Rid Vertices, Rid Indices, int Count)> Instances { get; } = [];

    // The map's own sheet: every tile where the geometry expects it, with the pixels Papermon repaints
    private byte[] Sheet(Func<string, TileAtlas> atlas)
    {
        var meta = Field.Meta;
        int width = meta.TextureWidth, height = meta.TextureHeight;
        var sheet = new byte[width * height * 4];
        var target = MemoryMarshal.Cast<byte, uint>(sheet.AsSpan());
        var tiles = Field.File.Values<ushort>("TILE");
        var modes = Field.File.Bytes("MODE");
        int next = 0;
        foreach (var pair in meta.Pairs)
        {
            var art = _art[pair.Name] = atlas(pair.Name);
            var under = MemoryMarshal.Cast<byte, uint>(art.Under.AsSpan());
            var over = MemoryMarshal.Cast<byte, uint>(art.Over.AsSpan());
            for (int n = 0; n < pair.Count; n++, next += 3)
            {
                int slot = tiles[next], px = tiles[next + 1], py = tiles[next + 2];
                int from = slot / art.Columns * 16 * art.Columns * 16 + slot % art.Columns * 16, mode = modes.Length > 0 ? modes[next / 3] : 0;
                for (int y = 0; y < 16 && py + y < height; y++)
                {
                    for (int x = 0; x < 16 && px + x < width; x++)
                    {
                        int source = from + y * art.Columns * 16 + x;
                        uint top = mode == 1 ? 0 : over[source];
                        target[(py + y) * width + px + x] = top >> 24 != 0 || mode == 2 ? top : under[source];
                    }
                }
            }
        }

        // Pictures of the builder's own, such as a roof's or a building's
        var pictures = MemoryMarshal.Cast<byte, uint>(Field.File.Bytes("PICS").AsSpan());
        foreach (int[] picture in meta.Pictures)
        {
            var (left, top, w, h) = (picture[0], picture[1], picture[2], picture[3]);
            for (int y = 0; y < h; y++)
            {
                pictures.Slice(y * w, w).CopyTo(target[((top + y) * width + left)..]);
            }

            pictures = pictures[(w * h)..];
        }

        Trim(target, width, height);
        return sheet;
    }

    // The single pixels Papermon repaints, which go over whatever tile is there
    private void Trim(Span<uint> sheet, int width, int height)
    {
        var trim = Field.File.Values<float>("TRIM");
        for (int i = 0; i < trim.Length; i += 6)
        {
            int x = (int)trim[i], y = (int)trim[i + 1];
            if (x >= 0 && y >= 0 && x < width && y < height)
            {
                sheet[y * width + x] = Unit(trim[i + 2]) | (uint)Unit(trim[i + 3]) << 8 | (uint)Unit(trim[i + 4]) << 16 | (uint)Unit(trim[i + 5]) << 24;
            }
        }
    }

    private static string PrimaryOf(string pair) =>
        pair.Contains("__", StringComparison.Ordinal) ? pair.Split("__")[0] : OnBuilding.Contains(pair) ? "building" : "general";

    /// <summary>
    /// Repaints the blocks whose tiles the game has changed since <paramref name="before"/>: moving water, flowers, whatever its tilesets
    /// animate. Tiles of the primary tileset change on neighbouring maps' ground too. One thread at a time; <see cref="Refresh"/>
    /// shows the result.
    /// </summary>
    /// <param name="pair">The tileset pair the game has loaded.</param>
    /// <param name="primaryTiles">How many of the tiles are the primary tileset's.</param>
    public void Repaint(string pair, int primaryTiles, byte[] tiles, byte[] before)
    {
        using var painting = _painting.EnterScope();
        var meta = Field.Meta;
        int width = meta.TextureWidth, height = meta.TextureHeight, next = 0;
        string primary = PrimaryOf(pair);
        var sheet = MemoryMarshal.Cast<byte, uint>(_sheet.AsSpan());
        var cells = Field.File.Values<ushort>("TILE");
        bool painted = false;
        foreach (var use in meta.Pairs)
        {
            bool same = use.Name == pair;
            if (_art[use.Name].Live is { } live && (same || PrimaryOf(use.Name) == primary))
            {
                var changed = live.Changed(tiles, before, same ? LiveArt.Tiles : primaryTiles);
                for (int n = 0; n < use.Count && changed.Count > 0; n++)
                {
                    int px = cells[next + n * 3 + 1], py = cells[next + n * 3 + 2];
                    if (changed.TryGetValue(cells[next + n * 3], out uint[]? block))
                    {
                        painted = true;
                        for (int y = 0; y < 16 && py + y < height; y++)
                        {
                            block.AsSpan(y * 16, Math.Min(16, width - px)).CopyTo(sheet[((py + y) * width + px)..]);
                        }
                    }
                }
            }

            next += use.Count * 3;
        }

        if (painted)
        {
            Trim(sheet, width, height);
            Interlocked.Exchange(ref _repainted, Coloured());
        }
    }

    /// <summary>Shows the map with other colours in one of its own pair's palettes. <see cref="Refresh"/> shows the result.</summary>
    public void Recolour(int bank, ushort[] colours)
    {
        if (ReferenceEquals(colours, _inks) || _art.GetValueOrDefault(Field.Meta.Primary)?.Live is not { } live)
        {
            return;
        }

        _inks = colours;
        using var painting = _painting.EnterScope();
        _swaps = live.Swaps(bank, colours);
        Interlocked.Exchange(ref _repainted, Coloured());
    }

    // A copy of the sheet as it's shown
    private byte[] Coloured()
    {
        byte[] sheet = [.. _sheet];
        if (_swaps is { } swaps)
        {
            foreach (ref uint pixel in MemoryMarshal.Cast<byte, uint>(sheet.AsSpan()))
            {
                pixel = swaps.GetValueOrDefault(pixel, pixel);
            }
        }

        return sheet;
    }

    public TileAtlas? Art(string pair) => _art.GetValueOrDefault(pair);

    /// <summary>The game's tiles as this map last showed them, or null while it shows them as first loaded.</summary>
    public byte[]? Painted { get; set; }

    /// <summary>A pair's tiles as the game first loads them, or null when this map doesn't use the pair.</summary>
    public byte[]? Loaded(string pair) => _art.GetValueOrDefault(pair)?.Live?.First;

    /// <summary>Shows what <see cref="Repaint"/> made last. Render thread.</summary>
    public void Refresh(Gpu gpu)
    {
        if (Interlocked.Exchange(ref _repainted, null) is { } sheet)
        {
            gpu.Device.TextureUpdate(Texture.Texture, 0, sheet);
        }
    }

    private static byte Unit(float value) => (byte)(Math.Clamp(value, 0, 1) * 255 + .5f);

    private static byte[] SoftStamp()
    {
        var stamp = new byte[48 * 48];
        for (int j = 0; j < 48; j++)
        {
            for (int i = 0; i < 48; i++)
            {
                double u = (i - 23.5) / 24, v = (j - 23.5) / 24, r = Math.Min(1, u * u + v * v);
                stamp[j * 48 + i] = Unit((float)(.82 * Math.Max(0, Math.Exp(-3.85 * r) - .021)));
            }
        }

        return stamp;
    }

    // Blends soft round stamps into a picture as the graphics card would: colour, place and size for each
    private static void Stamp(byte[] picture, int width, int height, ReadOnlySpan<float> stamps, int channels, bool add)
    {
        for (int i = 0; i < stamps.Length; i += 8)
        {
            var s = stamps.Slice(i, 8);
            float alpha = Unit(s[3]) / 255f, left = s[4] - 24 * s[6], top = s[5] - 24 * s[7];
            int x0 = Math.Max(0, (int)MathF.Ceiling(left - .5f)), x1 = Math.Min(width - 1, (int)MathF.Ceiling(left + 48 * s[6] - .5f) - 1);
            int y0 = Math.Max(0, (int)MathF.Ceiling(top - .5f)), y1 = Math.Min(height - 1, (int)MathF.Ceiling(top + 48 * s[7] - .5f) - 1);
            for (int y = y0; y <= y1; y++)
            {
                float v = Math.Clamp((y + .5f - top) / s[7] - .5f, 0, 47);
                for (int x = x0; x <= x1; x++)
                {
                    float cover = Sample(Math.Clamp((x + .5f - left) / s[6] - .5f, 0, 47), v) * alpha;
                    int at = (y * width + x) * 4;
                    for (int k = 0; k < 3; k++)
                    {
                        if ((channels & 1 << k) != 0)
                        {
                            float under = picture[at + k] / 255f, ink = Unit(s[k]) / 255f;
                            picture[at + k] = Unit(add ? under + ink * cover : ink * cover + under * (1 - cover));
                        }
                    }
                }
            }
        }
    }

    private static float Sample(float u, float v)
    {
        int a = (int)u, b = (int)v, c = Math.Min(47, a + 1), d = Math.Min(47, b + 1);
        float fu = u - a, fv = v - b;
        float top = Soft[b * 48 + a] * (1 - fu) + Soft[b * 48 + c] * fu, bottom = Soft[d * 48 + a] * (1 - fu) + Soft[d * 48 + c] * fu;
        return (top * (1 - fv) + bottom * fv) / 255;
    }

    /// <summary>Whether all of it is on the graphics card.</summary>
    public bool Uploaded { get; private set; }

    /// <summary>Puts what's left of the map on the graphics card at once. Render thread.</summary>
    public void Upload(Gpu gpu)
    {
        while (UploadMore(gpu))
        {
        }
    }

    /// <summary>
    /// Puts a little more of the map on the graphics card, so that a map the player hasn't reached yet costs no frame much. False when
    /// it's all there. Render thread.
    /// </summary>
    public bool UploadMore(Gpu gpu)
    {
        if (Uploaded)
        {
            return false;
        }

        _upload ??= Pieces(gpu).GetEnumerator();
        Uploaded = !_upload.MoveNext();
        return !Uploaded;
    }

    private IEnumerable<int> Pieces(Gpu gpu)
    {
        _gpu = gpu;
        var meta = Field.Meta;
        int w = meta.X1 - meta.X0 + 1, h = meta.Z1 - meta.Z0 + 1;
        const RenderingDevice.DataFormat Rgba = RenderingDevice.DataFormat.R8G8B8A8Unorm;
        byte[] vertices = Field.File.Bytes("VERT"), indices = Field.File.Bytes("INDX");
        Mesh = gpu.Reserve(vertices.Length, indices.Length);
        foreach (int piece in gpu.Fill(Mesh.Vertices, vertices).Concat(gpu.Fill(Mesh.Indices, indices)))
        {
            yield return piece;
        }

        _texture = gpu.Picture(meta.TextureWidth, meta.TextureHeight, Rgba, _sheet);
        _shade = gpu.Picture(w * 12, h * 12, Rgba, _contact);
        Glow = _glow is null ? null : gpu.Picture(w * 6, h * 6, Rgba, _glow);
        Shore = meta.Water is null ? null : gpu.Picture(w, h, Rgba, Field.File.Bytes("SHOR"));
        Ground = _hills is null ? null : gpu.Picture(w, h, RenderingDevice.DataFormat.R32G32Sfloat, _hills);
        LowShore = Shore is null || Falls is null ? null : gpu.Picture(w, h, Rgba, Falls.Shore(Field.File.Bytes("SHOR"), meta.X0, meta.Z0, w));

        yield return 0;

        var (solid, glass) = Split();
        _solid = gpu.Own(gpu.Device.IndexArrayCreate(Mesh.Indices, 0, (uint)solid));
        if (glass > 0)
        {
            _glass = gpu.Own(gpu.Device.IndexArrayCreate(Mesh.Indices, (uint)solid, (uint)glass));
        }

        if (Falls is { } falls)
        {
            uint corners = (uint)(falls.Rest.Length / sizeof(uint));
            _rest = gpu.Own(gpu.Device.IndexBufferCreate(corners, RenderingDevice.IndexBufferFormat.Uint32, [], false));
            foreach (int piece in gpu.Fill(_rest, falls.Rest))
            {
                yield return piece;
            }

            _restArray = gpu.Own(gpu.Device.IndexArrayCreate(_rest, 0, corners));
            Low = (_restArray, gpu.Mesh(falls.Vertices, falls.Indices));
        }

        foreach (var placed in _placed)
        {
            var file = _models[placed.Model].Value;
            var rows = gpu.Own(gpu.Device.VertexBufferCreate((uint)placed.Rows.Length, placed.Rows));
            var mesh = gpu.Mesh(file.Bytes("VERT"), file.Bytes("INDX"), rows);
            _made.Add((mesh, rows));
            Instances.Add((mesh.VertexArray, mesh.IndexArray, placed.Count));
        }

        // The card has them now
        Field.File.Drop("VERT", "INDX", "INST", "PICS");
        Falls?.Drop();
    }

    // What the level ground and water in the outermost row of blocks look like on average
    private (float R, float G, float B) RimColour()
    {
        const int Size = 16, Upward = 6;
        var corners = Field.File.Values<float>("VERT");
        var (left, right, north) = (float.MaxValue, float.MinValue, float.MaxValue);
        for (int i = 0; i < corners.Length; i += Size)
        {
            (left, right, north) = (MathF.Min(left, corners[i]), MathF.Max(right, corners[i]), MathF.Min(north, corners[i + 2]));
        }

        int width = Field.Meta.TextureWidth, height = Field.Meta.TextureHeight, count = 0;
        var sheet = MemoryMarshal.Cast<byte, uint>(_sheet.AsSpan());
        (long R, long G, long B) sum = default;
        for (int i = 0; i < corners.Length; i += Size)
        {
            var c = corners.Slice(i, Size);
            bool isRim = c[0] < left + 1.01f || c[0] > right - 1.01f || c[2] < north + 1.01f;
            int x = (int)((c[12] + c[14]) / 2 * width), y = (int)((c[13] + c[15]) / 2 * height);
            if (isRim && c[Upward] > .9f && c[8] is 0 or 2 or 5 or 19 or 20 && x > 1 && y > 1 && x < width - 6 && y < height - 6)
            {
                foreach (int at in new[] { y * width + x, (y - 2) * width + x + 5, (y + 5) * width + x - 2 })
                {
                    uint pixel = sheet[at];
                    if (pixel >> 24 > 127)
                    {
                        sum = (sum.R + (pixel & 255), sum.G + (pixel >> 8 & 255), sum.B + (pixel >> 16 & 255));
                        count++;
                    }
                }
            }
        }

        return count == 0 ? (.45f, .62f, .5f) : (sum.R / (255f * count), sum.G / (255f * count), sum.B / (255f * count));
    }

    // Glass is last in the list of triangles, and is drawn after everything else
    private (int Solid, int Glass) Split()
    {
        var runs = Field.File.Values<float>("RUNS");
        int solid = 0, glass = 0;
        for (int i = 0; i < runs.Length; i += 9)
        {
            if (runs[i + 2] == 0)
            {
                solid = Math.Max(solid, (int)(runs[i] + runs[i + 1]));
            }
            else
            {
                glass += (int)runs[i + 1];
            }
        }

        return (solid, glass);
    }

    private static InvalidOperationException NotUploaded() => new("The map isn't on the graphics card.");

    public void Dispose()
    {
        if (_gpu is not { } gpu)
        {
            return;
        }

        gpu.Free(_solid, _glass);
        gpu.Free(_restArray, _rest);
        if (Low is { } low)
        {
            gpu.Free(low.Upright);
        }

        gpu.Free(Mesh);
        foreach (var (mesh, rows) in _made)
        {
            gpu.Free(mesh);
            gpu.Free(rows);
        }

        foreach (var picture in new[] { _texture, _shade, Glow, Shore, LowShore, Ground })
        {
            gpu.Free(picture);
        }

        _gpu = null;
    }
}
