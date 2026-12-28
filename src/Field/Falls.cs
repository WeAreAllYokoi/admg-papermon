// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>One cell's width of a waterfall: its rows, from the first to the one after the last, and the heights it falls between.</summary>
internal sealed record Fall(int X, int Top, int End, float High, float Low)
{
    // The wall of water stands this far north of the pool's first row
    private const float Back = .02f;

    public float Wall => End - Back;
}

/// <summary>
/// A map's waterfalls for the low view. Papermon lays a fall as one sheet that slopes over all its rows, which looks like a drop from high up
/// and like a slide from low down. Here the river goes on over those rows, and the water falls straight down where they end.
/// </summary>
internal sealed class Falls
{
    private const int Size = 16, Kind = 8, Falling = 17;
    private readonly List<float> _vertices = [];
    private readonly List<uint> _indices = [];
    private readonly Dictionary<(int X, int Z), Fall> _cells = [];

    private Falls()
    {
    }

    public ReadOnlySpan<byte> Vertices => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_vertices));

    public ReadOnlySpan<byte> Indices => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_indices));

    /// <summary>The map's own triangles without the sloping sheets.</summary>
    public byte[] Rest { get; private set; } = [];

    /// <summary>Lets go of what the graphics card has now. Where the falls are stays known.</summary>
    public void Drop()
    {
        Rest = [];
        _vertices.Clear();
        _indices.Clear();
        _vertices.TrimExcess();
        _indices.TrimExcess();
    }

    /// <summary>The fall that a cell is part of, or null.</summary>
    public Fall? At(int x, int z) => _cells.GetValueOrDefault((x, z));

    /// <summary>
    /// Where someone at (x, z) is on a fall, or null when they aren't on one: up the wall of water while they cross its last row, and how far
    /// they're held in front of it till then.
    /// </summary>
    public (float Height, float South)? On(float x, float z)
    {
        const float Reach = .8f, Front = .14f;
        int column = (int)MathF.Floor(x + .5f);
        if ((At(column, (int)MathF.Floor(z)) ?? At(column, (int)MathF.Ceiling(z))) is not { } fall)
        {
            return null;
        }

        float done = Math.Clamp((fall.End - z) / Reach, 0, 1), left = Math.Clamp((fall.End - z - Reach) / (1 - Reach), 0, 1);
        float held = MathF.Max(0, fall.End + Front - (z + .78f)) * (1 - left);
        return (fall.Low + (fall.High - fall.Low) * done * done * (3 - 2 * done), fall.End - z < 1 ? held : 0);
    }

    /// <summary>
    /// Where the water is deep and where it's near a shore, with the rivers going on to the edge: a point for each cell, with the depth in red and
    /// what feeds a fall in green.
    /// </summary>
    /// <param name="shore">The map's own, which takes a fall for a shore.</param>
    public byte[] Shore(ReadOnlySpan<byte> shore, int left, int top, int width)
    {
        // How far up a river its deepest place is looked for
        const int Upstream = 8;
        byte[] now = shore.ToArray();
        int At(int x, int z) => x >= left && x < left + width && z >= top && ((z - top) * width + x - left) * 4 is var at && at < now.Length ? at : -1;
        foreach (var fall in _cells.Values.Distinct())
        {
            int above = At(fall.X, fall.Top - 1), deep = Enumerable.Range(1, Upstream).Select(i => At(fall.X, fall.Top - i)).Where(at => at >= 0).DefaultIfEmpty(-1)
                .MaxBy(at => at < 0 ? -1 : now[at]);
            if (above < 0 || deep < 0)
            {
                continue;
            }

            byte feeds = now[above + 1];
            byte[] river = [now[deep], 0, now[deep + 2], now[deep + 3]];
            for (int z = fall.Top - 1; z < fall.End; z++)
            {
                if (At(fall.X, z) is >= 0 and var at)
                {
                    river.CopyTo(now, at);
                    now[at + 1] = z == fall.End - 1 ? feeds : (byte)0;
                }
            }
        }

        return now;
    }

    /// <summary>A map's falls, or null when it has none.</summary>
    /// <param name="solid">How many of the map's corners belong to what isn't glass.</param>
    public static Falls? Of(ReadOnlySpan<float> corners, ReadOnlySpan<uint> faces, int solid)
    {
        var sheets = new Dictionary<(int X, int Top), Sheet>();
        for (int i = 0; i + 2 < solid; i += 3)
        {
            if (RunOf(corners, faces.Slice(i, 3)) is { } run)
            {
                (sheets.TryGetValue(run, out var sheet) ? sheet : sheets[run] = new Sheet()).Take(corners, faces.Slice(i, 3));
            }
        }

        if (sheets.Count == 0)
        {
            return null;
        }

        var rivers = Rivers(corners, faces[..solid], sheets);
        var falls = new Falls();
        foreach (var (run, sheet) in sheets)
        {
            if (rivers.TryGetValue(run, out var river))
            {
                falls.Raise(new Fall(run.X, run.Top, run.Top + sheet.Length, sheet.High, sheet.Low), river, sheet);
            }
        }

        if (falls._cells.Count == 0)
        {
            return null;
        }

        var rest = new List<uint>(solid);
        for (int i = 0; i + 2 < solid; i += 3)
        {
            var face = faces.Slice(i, 3);
            if (RunOf(corners, face) is not { } run || !falls._cells.ContainsKey(run))
            {
                rest.AddRange(face);
            }
        }

        falls.Rest = MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(rest)).ToArray();
        return falls;
    }

    // What a sheet says about its fall. Its corners carry how far they are from its top, and how long it is.
    private sealed class Sheet
    {
        public int Length { get; private set; }

        public float High { get; private set; } = float.MinValue;

        public float Low { get; private set; } = float.MaxValue;

        public bool LeftBank { get; private set; }

        public bool RightBank { get; private set; }

        public void Take(ReadOnlySpan<float> corners, ReadOnlySpan<uint> face)
        {
            foreach (uint corner in face)
            {
                var c = corners.Slice((int)corner * Size, Size);
                Length = (int)MathF.Round(c[4]);
                (High, Low) = (MathF.Max(High, c[1]), MathF.Min(Low, c[1]));
                LeftBank |= c[12] < .01f;
                RightBank |= c[13] < .01f;
            }
        }
    }

    private static (int X, int Top)? RunOf(ReadOnlySpan<float> corners, ReadOnlySpan<uint> face)
    {
        var a = corners.Slice((int)face[0] * Size, Size);
        if (a[Kind] != Falling)
        {
            return null;
        }

        float left = a[0], right = a[0];
        foreach (uint corner in face)
        {
            float x = corners[(int)corner * Size];
            (left, right) = (MathF.Min(left, x), MathF.Max(right, x));
        }

        // The side of a fall lies on the line between two cells, and belongs to the one whose bank is there
        int column = right - left > .01f ? (int)MathF.Floor(left + .01f) : (int)MathF.Round(left) - (a[13] < .01f ? 1 : 0);
        return (column, (int)MathF.Round(a[2] - a[3]));
    }

    // The level water right above each fall, as corners of triangles, one list or as many as the fall has rows
    private static Dictionary<(int X, int Top), List<float>[]> Rivers(ReadOnlySpan<float> corners, ReadOnlySpan<uint> faces, Dictionary<(int X, int Top), Sheet> sheets)
    {
        var found = new Dictionary<(int X, int Top), List<float>>();
        var level = new Dictionary<(int X, int Z), List<float>>();
        var columns = sheets.Keys.Select(run => run.X).ToHashSet();
        for (int i = 0; i + 2 < faces.Length; i += 3)
        {
            var a = corners.Slice((int)faces[i] * Size, Size);
            if (a[Kind] is not (2 or 19 or 20 or (>= 34 and <= 37)))
            {
                continue;
            }

            ReadOnlySpan<float> b = corners.Slice((int)faces[i + 1] * Size, Size), c = corners.Slice((int)faces[i + 2] * Size, Size);
            var run = ((int)MathF.Floor((a[0] + b[0] + c[0]) / 3), (int)MathF.Floor((a[2] + b[2] + c[2]) / 3) + 1);
            if (!columns.Contains(run.Item1) || MathF.Abs(b[1] - a[1]) >= .02f || MathF.Abs(c[1] - a[1]) >= .02f)
            {
                continue;
            }

            float[] three = [.. a, .. b, .. c];
            Keep(level, (run.Item1, run.Item2 - 1));
            if (sheets.TryGetValue(run, out var sheet) && MathF.Abs(a[1] - sheet.High) < .12f)
            {
                Keep(found, run);
            }

            void Keep(Dictionary<(int, int), List<float>> water, (int, int) at)
            {
                var river = water.TryGetValue(at, out var known) ? known : water[at] = [];
                river.AddRange(three);
            }
        }

        var rivers = found.ToDictionary(pair => pair.Key, pair => new[] { pair.Value });
        foreach (var (run, sheet) in sheets)
        {
            if (!found.ContainsKey(run) && Borrowed(level, run, sheet) is { Length: > 0 } rows)
            {
                rivers[run] = rows;
            }
        }

        return rivers;
    }

    // A fall that comes out from under a bridge has no water right above it, and gets a stretch of the river further up, and of the pool below
    // when that's too short. The river's last row has the bridge's edge in its picture, so it's only used when there's no other.
    private static List<float>[] Borrowed(Dictionary<(int X, int Z), List<float>> level, (int X, int Top) run, Sheet sheet)
    {
        int[] column = [.. level.Keys.Where(cell => cell.X == run.X).Select(cell => cell.Z).OrderBy(z => z < run.Top ? 0 : 1).ThenBy(z => Math.Abs(z - run.Top))];
        int[] rows = [.. column.Skip(column.Length > sheet.Length ? 1 : 0).Take(sheet.Length).Order()];
        return [.. rows.Select(z =>
        {
            var river = level[(run.X, z)].ToList();
            for (int i = 0; i < river.Count; i += Size)
            {
                (river[i + 1], river[i + 2]) = (sheet.High, river[i + 2] + run.Top - 1 - z);
            }

            return river;
        })];
    }

    private void Raise(Fall fall, List<float>[] rivers, Sheet sheet)
    {
        for (int z = fall.Top; z < fall.End; z++)
        {
            _cells[(fall.X, z)] = fall;
            var river = rivers[(z - fall.Top) % rivers.Length];
            for (int i = 0; i < river.Count; i += Size)
            {
                _indices.Add((uint)(_vertices.Count / Size));
                _vertices.AddRange(river[i..(i + Size)]);
                _vertices[^(Size - 2)] += z - fall.Top + 1;
            }
        }

        // The water speeds up on its way to the edge, bends over it and drops. Papermon's water takes how far it has come.
        const float Run = .42f, Bend = .09f;
        float wall = fall.Wall, drop = fall.High - fall.Low, length = Run + drop;
        Strip(fall.X, (wall - Run, fall.High + .006f, 0), (wall - Bend, fall.High + .006f, Run - Bend), (0, 1, 0));
        Strip(fall.X, (wall - Bend, fall.High + .006f, Run - Bend), (wall - .02f, fall.High - .05f, Run), (0, .8f, .6f));
        Strip(fall.X, (wall - .02f, fall.High - .05f, Run), (wall, fall.High - .16f, Run + .1f), (0, .4f, .9f));
        Strip(fall.X, (wall, fall.High - .16f, Run + .1f), (wall, fall.Low, length), (0, 0, 1));

        void Strip(int x, (float Z, float Y, float Along) from, (float Z, float Y, float Along) to, (float X, float Y, float Z) normal)
        {
            uint first = (uint)(_vertices.Count / Size);
            foreach (var (side, at) in new[] { (0, from), (1, from), (1, to), (0, to) })
            {
                _vertices.AddRange([x + side, at.Y, at.Z, at.Along, length, normal.X, normal.Y, normal.Z, Falling, 1, 1, 1,
                    sheet.LeftBank ? side : 1, sheet.RightBank ? 1 - side : 1, 1, 0]);
            }

            _indices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
        }
    }
}
