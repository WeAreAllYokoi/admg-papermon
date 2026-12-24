// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using System.Text.Json;

namespace PapermonField;

/// <summary>Some of a map's cells: from the first column and row up to, not including, the last.</summary>
internal readonly record struct CellRect(int X0, int Z0, int X1, int Z1)
{
    public bool Holds(float x, float z) => x >= X0 && x < X1 && z >= Z0 && z < Z1;

    public bool Meets(CellRect other) => X0 < other.X1 && other.X0 < X1 && Z0 < other.Z1 && other.Z0 < Z1;

    public CellRect With(CellRect other) => new(Math.Min(X0, other.X0), Math.Min(Z0, other.Z0), Math.Max(X1, other.X1), Math.Max(Z1, other.Z1));

    public CellRect Moved(int x, int z) => new(X0 + x, Z0 + z, X1 + x, Z1 + z);
}

/// <summary>A piece as it goes on a map: the cells it takes the place of there, and how far it moves from where it was cut.</summary>
internal sealed record PlacedPiece(BlockFile File, CellRect[] Cells, int MoveX = 0, int MoveZ = 0)
{
    /// <summary>Whether it's flat ground, for blocks that nothing is built for yet.</summary>
    public bool Flat { get; init; }
}

/// <summary>
/// Cuts part of a built map out as a piece, and puts pieces in place of a map's own cells. The setup builds a map again with the
/// blocks the game changes, and keeps only the cells around them. A map whose blocks have changed is joined from its own file and those.
/// </summary>
internal static class FieldPieces
{
    private const int Floats = 16, V = 4, SampleTop = 13, SampleBottom = 15, InstanceFloats = Gpu.InstanceBytes / 4;
    private const float Close = 1e-5f;

    /// <summary>What one of these cells holds of a built map. With <paramref name="closed"/>, walls on their far edges too.</summary>
    public static BlockFile Cut(BlockFile map, CellRect[] cells, bool closed = false)
    {
        var meta = Field.MetaOf(map);
        var mesh = new MeshCut(map.Values<float>("VERT").ToArray(), closed);
        var (solid, glass) = Triangles(map);
        uint[] kept = mesh.Inside(solid, cells), clear = mesh.Inside(glass, cells);
        var (vertices, indices) = mesh.Compact([.. kept, .. clear]);

        // Only the rows of the sheet that these cells use
        float top = 1, bottom = 0;
        for (int i = 0; i < vertices.Length; i += Floats)
        {
            top = Math.Min(top, Math.Min(vertices[i + V], vertices[i + SampleTop]));
            bottom = Math.Max(bottom, Math.Max(vertices[i + V], vertices[i + SampleBottom]));
        }

        int first = bottom < top ? 0 : Math.Clamp((int)(top * meta.TextureHeight) / 16 * 16, 0, meta.TextureHeight - 1);
        int end = bottom < top ? 16 : Math.Clamp(((int)MathF.Ceiling(bottom * meta.TextureHeight) + 15) / 16 * 16, first + 1, meta.TextureHeight);
        for (int i = 0; i < vertices.Length; i += Floats)
        {
            foreach (int at in new[] { V, SampleTop, SampleBottom })
            {
                vertices[i + at] = (vertices[i + at] * meta.TextureHeight - first) / (end - first);
            }
        }

        var blocks = new Dictionary<string, byte[]>
        {
            ["VERT"] = Bytes(vertices), ["INDX"] = Bytes(indices), ["RUNS"] = Runs(kept.Length, clear.Length),
        };
        var (pairs, tiles, modes) = Tiles(map, meta, first, end);
        var (pictures, pixels) = Pictures(map, meta, first, end);
        (blocks["TILE"], blocks["MODE"], blocks["PICS"]) = (Bytes(tiles), modes, pixels);
        blocks["TRIM"] = Rows(map, "TRIM", 6, r => r[1] >= first && r[1] < end, r => r[1] -= first);
        var near = new Nearby(cells);
        bool Here(float x, float z) => near.Holds(x, z);
        var (models, instances) = Instances(map, meta, r => Here(r[0], r[2]), _ => { });
        blocks["INST"] = instances;
        foreach (var (name, size) in Stamped)
        {
            blocks[name] = Rows(map, name, 8, r => Here(r[4] / size + meta.X0, r[5] / size + meta.Z0), _ => { });
        }

        foreach (var (name, size) in ByCell)
        {
            blocks[name] = Rows(map, name, size, r => Here(r[0], r[1]), _ => { });
        }

        blocks["LEDG"] = Ledges(map, Here, 0, 0);
        blocks["CELL"] = map.Bytes("CELL");
        blocks["SHOR"] = map.Bytes("SHOR");
        blocks["META"] = Field.Describe(meta with
        {
            TextureHeight = end - first, Pairs = pairs, Pictures = pictures, Models = models, Feet = [.. meta.Feet.Where(f => Here(f[0], f[1]))],
        });
        return new BlockFile(blocks);
    }

    private static readonly (string, float)[] Stamped = [("CONT", 12), ("RAIS", 12), ("GLOW", 6)];
    private static readonly (string, int)[] ByCell = [("HIGH", 34), ("PROP", 4), ("DOOR", 4)];

    /// <summary>The map with pieces in place of its own cells.</summary>
    public static Field Join(BlockFile map, IReadOnlyList<PlacedPiece> pieces, bool closed = false)
    {
        var meta = Field.MetaOf(map);
        var others = pieces.Select(p => (Piece: p, Meta: Field.MetaOf(p.File))).ToArray();
        var taken = pieces.SelectMany(p => p.Cells).ToArray();
        var near = new Nearby(taken);
        bool Stays(float x, float z) => !near.Holds(x, z);
        int height = meta.TextureHeight + others.Sum(o => o.Meta.TextureHeight), width = meta.X1 - meta.X0 + 1;
        var blocks = new Dictionary<string, byte[]>();
        byte[] flags = [.. map.Bytes("CELL")], shore = [.. map.Bytes("SHOR")];
        var (solid, glass) = Triangles(map);
        var mesh = new MeshCut(map.Values<float>("VERT").ToArray(), closed);
        mesh.Scale(0, meta.TextureHeight, 0, height);

        // Where a flat block takes the place of something, the front of that goes too: it stands on the line to the next cell
        CellRect[] flat = [.. pieces.Where(p => p.Flat).SelectMany(p => p.Cells)];
        if (flat.Length > 0)
        {
            CellRect[] fronts = [.. pieces.Where(p => !p.Flat).SelectMany(p => p.Cells), .. flat.Select(c => c.Moved(0, 1))];
            var (standing, rest) = mesh.Fronts(solid);
            var (clearStanding, clearRest) = mesh.Fronts(glass);
            (solid, glass) = ([.. mesh.Outside(rest, taken), .. mesh.Outside(standing, fronts)], [.. mesh.Outside(clearRest, taken), .. mesh.Outside(clearStanding, fronts)]);
        }

        uint[] ownSolid = flat.Length > 0 ? solid : mesh.Outside(solid, taken), ownGlass = flat.Length > 0 ? glass : mesh.Outside(glass, taken);
        var solids = new List<uint[]> { ownSolid };
        var glasses = new List<uint[]> { ownGlass };
        var lists = Stamped.Select(s => s.Item1).Concat(ByCell.Select(b => b.Item1)).Append("TILE").Append("MODE").Append("PICS").Append("TRIM").Append("LEDG")
            .ToDictionary(name => name, _ => new List<byte[]>());
        var pairs = new List<PairUse>(meta.Pairs);
        var pictures = new List<int[]>(meta.Pictures);
        var feet = new List<float[]>(meta.Feet.Where(f => Stays(f[0], f[1])));
        foreach (string name in new[] { "TILE", "PICS", "TRIM" })
        {
            lists[name].Add(map.Bytes(name));
        }

        lists["MODE"].Add(Modes(map, meta));
        lists["LEDG"].Add(Ledges(map, Stays, 0, 0));
        foreach (var (name, size) in Stamped)
        {
            lists[name].Add(Rows(map, name, 8, r => Stays(r[4] / size + meta.X0, r[5] / size + meta.Z0), _ => { }));
        }

        foreach (var (name, size) in ByCell)
        {
            lists[name].Add(Rows(map, name, size, r => Stays(r[0], r[1]), _ => { }));
        }

        var (models, rows) = Instances(map, meta, r => Stays(r[0], r[2]), _ => { });
        var placed = new List<(ModelUse[] Models, byte[] Rows)> { (models, rows) };
        int down = meta.TextureHeight;
        float view = meta.ViewDepth, datum = meta.Datum;
        foreach (var (piece, other) in others)
        {
            // The cells asked for can be fewer than those the piece holds
            var from = piece.Cells.Select(c => c.Moved(-piece.MoveX, -piece.MoveZ)).ToArray();
            var within = new Nearby(from);
            bool Here(float x, float z) => within.Holds(x, z);
            var part = new MeshCut(piece.File.Values<float>("VERT").ToArray(), closed);
            part.Scale(down, other.TextureHeight, 0, height);
            var (pieceSolid, pieceGlass) = Triangles(piece.File);
            uint[] keptSolid = part.Inside(pieceSolid, from), keptGlass = part.Inside(pieceGlass, from);
            uint start = mesh.Append(part, piece.MoveX, piece.MoveZ);
            solids.Add([.. keptSolid.Select(i => i + start)]);
            glasses.Add([.. keptGlass.Select(i => i + start)]);

            int row = down;
            pairs.AddRange(other.Pairs);
            pictures.AddRange(other.Pictures.Select(p => new[] { p[0], p[1] + row, p[2], p[3] }));
            ushort[] tiles = piece.File.Values<ushort>("TILE").ToArray();
            for (int i = 2; i < tiles.Length; i += 3)
            {
                tiles[i] += (ushort)row;
            }

            lists["TILE"].Add(Bytes(tiles));
            lists["MODE"].Add(Modes(piece.File, other));
            lists["PICS"].Add(piece.File.Bytes("PICS"));
            lists["TRIM"].Add(Rows(piece.File, "TRIM", 6, _ => true, r => r[1] += row));
            lists["LEDG"].Add(Ledges(piece.File, Here, piece.MoveX, piece.MoveZ));

            // Stamps and model places count from their map's own corner
            int alongX = piece.MoveX + other.X0 - meta.X0, alongZ = piece.MoveZ + other.Z0 - meta.Z0;
            foreach (var (name, size) in Stamped)
            {
                lists[name].Add(Rows(piece.File, name, 8, r => Here(r[4] / size + other.X0, r[5] / size + other.Z0), r =>
                {
                    r[4] += alongX * size;
                    r[5] += alongZ * size;
                }));
            }

            foreach (var (name, size) in ByCell)
            {
                lists[name].Add(Rows(piece.File, name, size, r => Here(r[0], r[1]), r =>
                {
                    r[0] += piece.MoveX;
                    r[1] += piece.MoveZ;
                }));
            }

            placed.Add(Instances(piece.File, other, r => Here(r[0], r[2]), r =>
            {
                r[0] += piece.MoveX;
                r[2] += piece.MoveZ;
                r[7] += alongX;
                r[8] += alongZ;
            }));
            feet.AddRange(other.Feet.Where(f => Here(f[0], f[1])).Select(f => new[] { f[0] + piece.MoveX, f[1] + piece.MoveZ, f[2] }));

            int otherWidth = other.X1 - other.X0 + 1;
            byte[] itsFlags = piece.File.Bytes("CELL"), itsShore = piece.File.Bytes("SHOR");
            foreach (var cells in piece.Cells)
            {
                for (int z = Math.Max(cells.Z0, meta.Z0); z < Math.Min(cells.Z1, meta.Z1 + 1); z++)
                {
                    for (int x = Math.Max(cells.X0, meta.X0); x < Math.Min(cells.X1, meta.X1 + 1); x++)
                    {
                        int to = (z - meta.Z0) * width + x - meta.X0, its = (z - piece.MoveZ - other.Z0) * otherWidth + x - piece.MoveX - other.X0;
                        flags[to] = itsFlags[its];
                        if (shore.Length > 0 && itsShore.Length > 0)
                        {
                            itsShore.AsSpan(its * 4, 4).CopyTo(shore.AsSpan(to * 4));
                        }
                    }
                }
            }

            down += other.TextureHeight;
            (view, datum) = (Math.Max(view, other.ViewDepth), Math.Min(datum, other.Datum));
        }

        foreach (var (name, parts) in lists)
        {
            blocks[name] = [.. parts.SelectMany(p => p)];
        }

        uint[] allSolid = [.. solids.SelectMany(s => s)], allGlass = [.. glasses.SelectMany(g => g)];
        (blocks["VERT"], blocks["INDX"]) = (mesh.Bytes(), Bytes([.. allSolid, .. allGlass]));
        blocks["RUNS"] = Runs(allSolid.Length, allGlass.Length);
        (blocks["CELL"], blocks["SHOR"]) = (flags, shore);
        var (allModels, allRows) = Merge(placed);
        blocks["INST"] = allRows;
        blocks["META"] = Field.Describe(meta with
        {
            TextureHeight = height, Pairs = [.. pairs], Pictures = [.. pictures], Models = allModels, Feet = [.. feet], ViewDepth = view, Datum = datum,
            Lit = meta.Lit || others.Any(o => o.Meta.Lit), Raised = meta.Raised || others.Any(o => o.Meta.Raised),
            Water = meta.Water ?? others.Select(o => o.Meta.Water).FirstOrDefault(w => w is not null),
        });
        if (shore.Length == 0 && others.FirstOrDefault(o => o.Meta.Water is not null).Piece is { MoveX: 0, MoveZ: 0 } wet)
        {
            blocks["SHOR"] = wet.File.Bytes("SHOR");
        }

        return new Field(new BlockFile(blocks));
    }

    private static byte[] Bytes<T>(ReadOnlySpan<T> values) where T : unmanaged => MemoryMarshal.AsBytes(values).ToArray();

    private static byte[] Bytes<T>(T[] values) where T : unmanaged => Bytes<T>(values.AsSpan());

    // Glass is last in a map's triangles
    private static (uint[] Solid, uint[] Glass) Triangles(BlockFile map)
    {
        var runs = map.Values<float>("RUNS");
        int solid = 0;
        for (int i = 0; i < runs.Length; i += 9)
        {
            solid = runs[i + 2] == 0 ? Math.Max(solid, (int)(runs[i] + runs[i + 1])) : solid;
        }

        var all = map.Values<uint>("INDX");
        return (all[..solid].ToArray(), all[solid..].ToArray());
    }

    private static byte[] Runs(int solid, int glass)
    {
        const float Far = 1e6f;
        float[] first = [0, solid, 0, -Far, Far, -Far, Far, -Far, Far], second = [solid, glass, 1, -Far, Far, -Far, Far, -Far, Far];
        return Bytes(glass == 0 ? first : [.. first, .. second]);
    }

    private static byte[] Rows(BlockFile map, string name, int size, Func<float[], bool> keep, Action<float[]> change)
    {
        var kept = new List<float>();
        float[] all = map.Values<float>(name).ToArray();
        for (int i = 0; i + size <= all.Length; i += size)
        {
            float[] row = all[i..(i + size)];
            if (keep(row))
            {
                change(row);
                kept.AddRange(row);
            }
        }

        return Bytes(kept.ToArray());
    }

    private static byte[] Ledges(BlockFile map, Func<float, float, bool> keep, int moveX, int moveZ)
    {
        var kept = new List<float>();
        float[] all = map.Values<float>("LEDG").ToArray();
        for (int i = 0, size; i < all.Length; i += size)
        {
            size = 4 + (int)all[i + 3] * 3;
            if (keep(all[i], all[i + 1]))
            {
                float[] row = all[i..(i + size)];
                row[0] += moveX;
                row[1] += moveZ;
                for (int p = 4; p < size; p += 3)
                {
                    row[p] += moveX;
                    row[p + 2] += moveZ;
                }

                kept.AddRange(row);
            }
        }

        return Bytes(kept.ToArray());
    }

    // One for each tile, where a map of Papermon's own leaves them all at the first
    private static byte[] Modes(BlockFile map, FieldMeta meta)
    {
        byte[] modes = map.Bytes("MODE");
        return modes.Length > 0 ? modes : new byte[meta.Pairs.Sum(p => p.Count)];
    }

    private static (PairUse[] Pairs, ushort[] Tiles, byte[] Modes) Tiles(BlockFile map, FieldMeta meta, int first, int end)
    {
        var all = map.Values<ushort>("TILE");
        byte[] modes = Modes(map, meta);
        var pairs = new List<PairUse>();
        var tiles = new List<ushort>();
        var kept = new List<byte>();
        int next = 0;
        foreach (var pair in meta.Pairs)
        {
            int count = 0;
            for (int n = 0; n < pair.Count; n++, next++)
            {
                int y = all[next * 3 + 2];
                if (y >= first && y < end)
                {
                    tiles.AddRange([all[next * 3], all[next * 3 + 1], (ushort)(y - first)]);
                    kept.Add(modes[next]);
                    count++;
                }
            }

            pairs.Add(new PairUse(pair.Name, count));
        }

        return ([.. pairs], [.. tiles], [.. kept]);
    }

    private static (int[][] Places, byte[] Pixels) Pictures(BlockFile map, FieldMeta meta, int first, int end)
    {
        byte[] all = map.Bytes("PICS");
        var places = new List<int[]>();
        using var pixels = new MemoryStream();
        int at = 0;
        foreach (int[] p in meta.Pictures)
        {
            int size = p[2] * p[3] * 4, top = Math.Max(p[1], first), bottom = Math.Min(p[1] + p[3], end);
            if (top < bottom)
            {
                places.Add([p[0], top - first, p[2], bottom - top]);
                pixels.Write(all, at + (top - p[1]) * p[2] * 4, (bottom - top) * p[2] * 4);
            }

            at += size;
        }

        return ([.. places], pixels.ToArray());
    }

    private static (ModelUse[] Models, byte[] Rows) Instances(BlockFile map, FieldMeta meta, Func<float[], bool> keep, Action<float[]> change)
    {
        float[] all = map.Values<float>("INST").ToArray();
        var models = new List<ModelUse>();
        var rows = new List<float>();
        int at = 0;
        foreach (var use in meta.Models)
        {
            int count = 0;
            for (int n = 0; n < use.Count; n++, at += InstanceFloats)
            {
                float[] row = all[at..(at + InstanceFloats)];
                if (keep(row))
                {
                    change(row);
                    rows.AddRange(row);
                    count++;
                }
            }

            if (count > 0)
            {
                models.Add(use with { Count = count });
            }
        }

        return ([.. models], Bytes(rows.ToArray()));
    }

    private static (ModelUse[] Models, byte[] Rows) Merge(List<(ModelUse[] Models, byte[] Rows)> parts)
    {
        var order = new List<ModelUse>();
        var rows = new Dictionary<string, List<byte>>();
        foreach (var (models, bytes) in parts)
        {
            int at = 0;
            foreach (var use in models)
            {
                if (!rows.TryGetValue(use.Name, out var list))
                {
                    rows[use.Name] = list = [];
                    order.Add(use);
                }

                list.AddRange(bytes.AsSpan(at, use.Count * Gpu.InstanceBytes));
                at += use.Count * Gpu.InstanceBytes;
            }
        }

        return ([.. order.Select(u => u with { Count = rows[u.Name].Count / Gpu.InstanceBytes })], [.. order.SelectMany(u => rows[u.Name])]);
    }

    /// <summary>Finds which of many cells, none of them on another, are near a place.</summary>
    private sealed class Nearby
    {
        private const int Few = 6;
        private readonly CellRect[] _cells;
        private readonly CellRect _all;
        private readonly int[]? _at;
        private readonly List<CellRect> _found = [];

        public Nearby(CellRect[] cells)
        {
            _cells = cells;
            if (cells.Length <= Few)
            {
                return;
            }

            _all = cells.Aggregate((a, b) => a.With(b));
            _at = new int[(_all.X1 - _all.X0) * (_all.Z1 - _all.Z0)];
            for (int n = 0; n < cells.Length; n++)
            {
                for (int z = cells[n].Z0; z < cells[n].Z1; z++)
                {
                    _at.AsSpan((z - _all.Z0) * (_all.X1 - _all.X0) + cells[n].X0 - _all.X0, cells[n].X1 - cells[n].X0).Fill(n + 1);
                }
            }
        }

        public bool Holds(float x, float z) => _at is null ? _cells.Any(c => c.Holds(x, z)) : _all.Holds(x, z) && At((int)MathF.Floor(x), (int)MathF.Floor(z)) > 0;

        /// <summary>The cells that something this big can reach, until the next call.</summary>
        public IReadOnlyList<CellRect> To(float x0, float z0, float x1, float z1)
        {
            if (_at is null)
            {
                return _cells;
            }

            _found.Clear();
            int right = Math.Min((int)MathF.Floor(x1 + Close), _all.X1 - 1), bottom = Math.Min((int)MathF.Floor(z1 + Close), _all.Z1 - 1);
            for (int z = Math.Max((int)MathF.Floor(z0 - Close), _all.Z0); z <= bottom; z++)
            {
                for (int x = Math.Max((int)MathF.Floor(x0 - Close), _all.X0); x <= right; x++)
                {
                    if (At(x, z) is > 0 and var n && !_found.Contains(_cells[n - 1]))
                    {
                        _found.Add(_cells[n - 1]);
                    }
                }
            }

            return _found;
        }

        private int At(int x, int z) => _at![(z - _all.Z0) * (_all.X1 - _all.X0) + x - _all.X0];
    }

    /// <summary>A map's corners, 16 numbers each, with the new ones that cutting its triangles makes.</summary>
    private sealed class MeshCut(float[] vertices, bool closed)
    {
        private float[] _all = vertices;
        private int _count = vertices.Length / Floats;

        public byte[] Bytes() => MemoryMarshal.AsBytes(_all.AsSpan(0, _count * Floats)).ToArray();

        /// <summary>Moves the corners' places on the sheet: rows of <paramref name="own"/> pixels, now from <paramref name="down"/> on a taller one.</summary>
        public void Scale(int down, int own, int first, int height)
        {
            for (int i = 0; i < _count * Floats; i += Floats)
            {
                _all[i + V] = (_all[i + V] * own - first + down) / height;
                _all[i + SampleTop] = (_all[i + SampleTop] * own - first + down) / height;
                _all[i + SampleBottom] = (_all[i + SampleBottom] * own - first + down) / height;
            }
        }

        public uint Append(MeshCut other, int moveX, int moveZ)
        {
            int start = _count;
            Room(other._count);
            other._all.AsSpan(0, other._count * Floats).CopyTo(_all.AsSpan(start * Floats));
            _count += other._count;
            for (int i = start * Floats; i < _count * Floats && (moveX | moveZ) != 0; i += Floats)
            {
                _all[i] += moveX;
                _all[i + 2] += moveZ;
            }

            return (uint)start;
        }

        /// <summary>Only the corners these triangles use.</summary>
        public (float[] Vertices, uint[] Indices) Compact(uint[] indices)
        {
            var places = new Dictionary<uint, uint>();
            var kept = new List<float>();
            var renamed = new uint[indices.Length];
            for (int i = 0; i < indices.Length; i++)
            {
                if (!places.TryGetValue(indices[i], out uint at))
                {
                    places[indices[i]] = at = (uint)places.Count;
                    kept.AddRange(_all.AsSpan((int)indices[i] * Floats, Floats));
                }

                renamed[i] = at;
            }

            return ([.. kept], renamed);
        }

        public uint[] Inside(uint[] triangles, CellRect[] cells)
        {
            var kept = new List<uint>();
            var near = new Nearby(cells);
            for (int i = 0; i < triangles.Length; i += 3)
            {
                var triangle = triangles.AsSpan(i, 3);
                var (x0, z0, x1, z1) = Bounds(triangle);
                foreach (var c in near.To(x0, z0, x1, z1))
                {
                    if (Apart(c, x0, z0, x1, z1))
                    {
                        continue;
                    }

                    if (x0 >= c.X0 && z0 >= c.Z0 && x1 <= c.X1 && z1 <= c.Z1)
                    {
                        kept.AddRange(triangle);
                    }
                    else
                    {
                        Fan(Within([.. triangle], c, null), kept);
                    }
                }
            }

            return [.. kept];
        }

        /// <summary>The faces to the south that stand on a line between cells, and all the others.</summary>
        public (uint[] Fronts, uint[] Others) Fronts(uint[] triangles)
        {
            const float Near = .02f;
            var fronts = new List<uint>();
            var others = new List<uint>();
            for (int i = 0; i < triangles.Length; i += 3)
            {
                var triangle = triangles.AsSpan(i, 3);
                var (_, z0, _, z1) = Bounds(triangle);
                bool front = z1 - z0 <= Close && Math.Abs(z0 - MathF.Round(z0)) < Near && _all[triangle[0] * Floats + 7] > .5f;
                (front ? fronts : others).AddRange(triangle);
            }

            return ([.. fronts], [.. others]);
        }

        public uint[] Outside(uint[] triangles, CellRect[] cells)
        {
            var kept = new List<uint>(triangles.Length);
            var near = new Nearby(cells);
            for (int i = 0; i < triangles.Length; i += 3)
            {
                var triangle = triangles.AsSpan(i, 3);
                var (x0, z0, x1, z1) = Bounds(triangle);
                bool whole = true;
                var around = near.To(x0, z0, x1, z1);
                foreach (var c in around)
                {
                    whole &= Apart(c, x0, z0, x1, z1);
                }

                if (whole)
                {
                    kept.AddRange(triangle);
                    continue;
                }

                List<List<uint>> parts = [[.. triangle]];
                foreach (var c in around)
                {
                    var rest = new List<List<uint>>();
                    foreach (var part in parts)
                    {
                        var (px0, pz0, px1, pz1) = Bounds(CollectionsMarshal.AsSpan(part));
                        if (Apart(c, px0, pz0, px1, pz1))
                        {
                            rest.Add(part);
                        }
                        else
                        {
                            Within(part, c, rest);
                        }
                    }

                    parts = rest;
                }

                foreach (var part in parts)
                {
                    Fan(part, kept);
                }
            }

            return [.. kept];
        }

        // A wall that stands exactly on an edge belongs to the cells after it. Between closed cells it's theirs and their surroundings' too.
        private bool Apart(CellRect c, float x0, float z0, float x1, float z1)
        {
            if (x1 < c.X0 - Close || x0 > c.X1 + Close || z1 < c.Z0 - Close || z0 > c.Z1 + Close)
            {
                return true;
            }

            return Side(x0, x1, c.X0, c.X1) || Side(z0, z1, c.Z0, c.Z1);

            bool Side(float low, float high, int from, int to) =>
                high - low <= Close ? !closed && Math.Abs(low - to) <= Close : high <= from + Close || low >= to - Close;
        }

        private (float X0, float Z0, float X1, float Z1) Bounds(ReadOnlySpan<uint> corners)
        {
            float x0 = float.MaxValue, z0 = float.MaxValue, x1 = float.MinValue, z1 = float.MinValue;
            foreach (uint corner in corners)
            {
                float x = _all[corner * Floats], z = _all[corner * Floats + 2];
                (x0, x1, z0, z1) = (Math.Min(x0, x), Math.Max(x1, x), Math.Min(z0, z), Math.Max(z1, z));
            }

            return (x0, z0, x1, z1);
        }

        private List<uint> Within(List<uint> part, CellRect c, List<List<uint>>? rest)
        {
            foreach (var (axis, edge, way) in new[] { (0, c.X0, 1), (0, c.X1, -1), (2, c.Z0, 1), (2, c.Z1, -1) })
            {
                if (closed && part.All(p => Math.Abs(_all[p * Floats + axis] - edge) <= Close))
                {
                    rest?.Add(part);
                    continue;
                }

                rest?.Add(Clip(part, axis, edge, -way));
                part = Clip(part, axis, edge, way);
                if (part.Count < 3)
                {
                    break;
                }
            }

            rest?.RemoveAll(p => p.Count < 3);
            return part;
        }

        // The part of a flat shape on one side of a line. What lies on the line alone isn't a shape.
        private List<uint> Clip(List<uint> part, int axis, int edge, int way)
        {
            var kept = new List<uint>(part.Count + 1);
            bool beyond = false;
            float Off(uint corner) => (_all[corner * Floats + axis] - edge) * way;
            for (int i = 0; i < part.Count; i++)
            {
                uint a = part[i], b = part[(i + 1) % part.Count];
                float from = Off(a), to = Off(b);
                beyond |= from > Close;
                if (from >= -Close)
                {
                    kept.Add(a);
                }

                if ((from > Close && to < -Close) || (from < -Close && to > Close))
                {
                    kept.Add(Between(a, b, from / (from - to)));
                }
            }

            // A shape that lies along the line stays whole on the side that owns it
            return beyond || part.All(p => Math.Abs(Off(p)) <= Close) && way > 0 ? kept : [];
        }

        private uint Between(uint a, uint b, float share)
        {
            Room(1);
            int to = _count * Floats;
            for (int i = 0; i < Floats; i++)
            {
                float from = _all[a * Floats + i];
                _all[to + i] = from + (_all[b * Floats + i] - from) * share;
            }

            return (uint)_count++;
        }

        private void Room(int more)
        {
            if ((_count + more) * Floats > _all.Length)
            {
                Array.Resize(ref _all, Math.Max((_count + more) * Floats, _all.Length + _all.Length / 8 + 1024));
            }
        }

        private static void Fan(List<uint> part, List<uint> kept)
        {
            for (int i = 1; i + 1 < part.Count; i++)
            {
                kept.AddRange([part[0], part[i], part[i + 1]]);
            }
        }
    }
}
