// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using System.Text.Json;

namespace PapermonField;

/// <summary>
/// Cuts part of a built map out as a piece, and puts pieces in place of a map's own cells. The setup builds a map again with the
/// blocks the game changes, and keeps only the cells around them. A map whose blocks have changed is joined from its own file and those.
/// </summary>
internal static class FieldPieces
{
    /// <summary>The numbers of a corner in the VERT block, and where in them its picture's row and the rows it may show are.</summary>
    public const int Floats = 16, V = 4, SampleTop = 13, SampleBottom = 15;

    /// <summary>Two places nearer to each other than this are the same.</summary>
    public const float Close = 1e-5f;
    private const int InstanceFloats = Gpu.InstanceBytes / 4;

    /// <summary>Where in a plant's numbers the row of its picture is, and how many rows are enough for any picture. Rocks and statues are placed as plants are.</summary>
    private const int PlantRow = 8, PlantRows = 4;

    /// <summary>What one of these cells holds of a built map. With <paramref name="closed"/>, walls on their far edges too.</summary>
    public static BlockFile Cut(BlockFile map, CellRect[] cells, bool closed = false)
    {
        var meta = Field.MetaOf(map);
        var mesh = new MeshCut(map.Values<float>("VERT").ToArray(), closed);
        var (solid, glass) = Triangles(map);
        uint[] kept = mesh.WithFronts(solid, cells, cells, cells), clear = mesh.WithFronts(glass, cells, cells, cells);
        var (vertices, indices) = mesh.Compact([.. kept, .. clear]);

        var near = new Nearby(cells);
        bool Here(float x, float z) => near.Holds(x, z);

        // Only the rows of the sheet that these cells use, their plants included
        float top = 1, bottom = 0;
        for (int i = 0; i < vertices.Length; i += Floats)
        {
            top = Math.Min(top, Math.Min(vertices[i + V], vertices[i + SampleTop]));
            bottom = Math.Max(bottom, Math.Max(vertices[i + V], vertices[i + SampleBottom]));
        }

        _ = Instances(map, meta, r => Here(r[0], r[2]), r =>
        {
            float row = MathF.Floor(r[PlantRow]) * 16 / meta.TextureHeight;
            (top, bottom) = (Math.Min(top, row), Math.Max(bottom, Math.Min(1, row + PlantRows * 16f / meta.TextureHeight)));
        });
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
        var (models, instances) = Instances(map, meta, r => Here(r[0], r[2]), r => r[PlantRow] -= first / 16f);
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
            InFront = OrNone((meta.InFront ?? []).Where(c => Here(c[0], c[1]))),
        });
        return new BlockFile(blocks);
    }

    private static readonly (string, float)[] Stamped = [("CONT", 12), ("RAIS", 12), ("GLOW", 6)];
    private static readonly (string, int)[] ByCell = [("HIGH", 34), ("PROP", 4), ("DOOR", 4), ("UNDR", 3)];

    /// <summary>The map with pieces in place of its own cells: their shapes, pictures, heights, doors and shade.</summary>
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

        // The front of what goes stands on the line to the next cell, and goes too. On the line before a piece, the map's own fronts stay
        // where the piece brings none.
        if (!closed)
        {
            CellRect[] fronts = [.. pieces.SelectMany(p => p.Opening), .. MeshCut.South(taken)];
            var (standing, rest) = mesh.Fronts(solid);
            var (clearStanding, clearRest) = mesh.Fronts(glass);
            (solid, glass) = ([.. mesh.Outside(rest, taken), .. mesh.Outside(standing, fronts)], [.. mesh.Outside(clearRest, taken), .. mesh.Outside(clearStanding, fronts)]);
        }

        uint[] ownSolid = closed ? mesh.Outside(solid, taken) : solid, ownGlass = closed ? mesh.Outside(glass, taken) : glass;
        var solids = new List<uint[]> { ownSolid };
        var glasses = new List<uint[]> { ownGlass };
        var lists = Stamped.Select(s => s.Item1).Concat(ByCell.Select(b => b.Item1)).Append("TILE").Append("MODE").Append("PICS").Append("TRIM").Append("LEDG")
            .ToDictionary(name => name, _ => new List<byte[]>());
        var pairs = new List<PairUse>(meta.Pairs);
        var pictures = new List<int[]>(meta.Pictures);
        var feet = new List<float[]>(meta.Feet.Where(f => Stays(f[0], f[1])));
        var inFront = new List<float[]>((meta.InFront ?? []).Where(c => Stays(c[0], c[1])));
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
            CellRect[] Back(CellRect[] cells) => [.. cells.Select(c => c.Moved(-piece.MoveX, -piece.MoveZ))];
            CellRect[] opening = Back(piece.Opening), all = Back(taken);
            uint[] keptSolid = part.WithFronts(pieceSolid, from, opening, all), keptGlass = part.WithFronts(pieceGlass, from, opening, all);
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

            // Stamps count from their map's own corner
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
                r[PlantRow] += row / 16f;
            }));
            feet.AddRange(other.Feet.Where(f => Here(f[0], f[1])).Select(f => new[] { f[0] + piece.MoveX, f[1] + piece.MoveZ, f[2] }));
            inFront.AddRange((other.InFront ?? []).Where(c => Here(c[0], c[1])).Select(c => new[] { c[0] + piece.MoveX, c[1] + piece.MoveZ, c[2] }));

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
            TextureHeight = height, Pairs = [.. pairs], Pictures = [.. pictures], Models = allModels, Feet = [.. feet], InFront = OrNone(inFront), ViewDepth = view, Datum = datum,
            Lit = meta.Lit || others.Any(o => o.Meta.Lit), Raised = meta.Raised || others.Any(o => o.Meta.Raised),
            Water = meta.Water ?? others.Select(o => o.Meta.Water).FirstOrDefault(w => w is not null),
        });
        if (shore.Length == 0 && others.FirstOrDefault(o => o.Meta.Water is not null).Piece is { MoveX: 0, MoveZ: 0 } wet)
        {
            blocks["SHOR"] = wet.File.Bytes("SHOR");
        }

        return new Field(new BlockFile(blocks));
    }

    private static float[][]? OrNone(IEnumerable<float[]> cells) => cells.ToArray() is { Length: > 0 } some ? some : null;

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
}
