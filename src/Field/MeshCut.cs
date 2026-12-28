// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using static PapermonField.FieldPieces;

namespace PapermonField;

/// <summary>A map's corners, 16 numbers each, with the new ones that cutting its triangles makes.</summary>
internal sealed class MeshCut(float[] vertices, bool closed)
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

    /// <summary>
    /// What's inside these cells, with the fronts on the line to the next ones, which show the pictures of the blocks behind them.
    /// </summary>
    /// <param name="opening">The cells whose first line counts too, unless the cell behind it is one of <paramref name="all"/>.</param>
    /// <param name="all">Every cell that's taken, in this piece or another. Each brings the fronts it stands behind itself.</param>
    public uint[] WithFronts(uint[] triangles, CellRect[] cells, CellRect[] opening, CellRect[] all)
    {
        if (closed)
        {
            return Inside(triangles, cells);
        }

        var (fronts, others) = Fronts(triangles);
        return [.. Inside(others, cells), .. Inside(fronts, South(cells)), .. Inside(Outside(fronts, South(all)), opening)];
    }

    /// <summary>These cells, one row further south.</summary>
    public static CellRect[] South(CellRect[] cells) => [.. cells.Select(c => c.Moved(0, 1))];

    /// <summary>The faces to the south that stand on a line between cells or just past it, and all the others.</summary>
    public (uint[] Fronts, uint[] Others) Fronts(uint[] triangles)
    {
        const float Near = .02f;
        var fronts = new List<uint>();
        var others = new List<uint>();
        for (int i = 0; i < triangles.Length; i += 3)
        {
            var triangle = triangles.AsSpan(i, 3);
            var (_, z0, _, z1) = Bounds(triangle);
            bool front = z1 - z0 <= Close && z0 - MathF.Round(z0) is >= -Close and < Near && _all[triangle[0] * Floats + 7] > .5f;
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

    // A wall that stands exactly on an edge belongs to the cells after it, though WithFronts gives those
    // to the south to the cells before it. Between closed cells it's theirs and their surroundings' too.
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
