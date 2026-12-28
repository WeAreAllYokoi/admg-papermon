// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>
/// How high the ground lies on each cell of a map, for the low view. The game's own heights leave out rock that nobody can walk on, so it's
/// read from what's built: a cell's lowest floor. A house, a lamp or a sign has ground under it, and a hill has nothing under its top.
/// </summary>
internal static class Hills
{
    // What a cell without any floor has
    private const float None = -100;
    private const int Size = 16, Kind = 8, Upward = 6;

    // How much of a cell a floor covers at least, and how level it is
    private const float Least = .35f, Level = .7f;

    /// <summary>Two numbers for each cell: its own ground, and the highest of the cells round it.</summary>
    public static byte[] Of(ReadOnlySpan<float> corners, ReadOnlySpan<uint> faces, int left, int top, int width, int height)
    {
        var floors = new List<(float Y, float Area)>?[width * height];
        for (int i = 0; i + 2 < faces.Length; i += 3)
        {
            ReadOnlySpan<float> a = corners.Slice((int)faces[i] * Size, Size), b = corners.Slice((int)faces[i + 1] * Size, Size);
            var c = corners.Slice((int)faces[i + 2] * Size, Size);
            int x = (int)MathF.Floor((a[0] + b[0] + c[0]) / 3) - left, z = (int)MathF.Floor((a[2] + b[2] + c[2]) / 3) - top;
            if (IsRock(a[Kind]) && a[Upward] + b[Upward] + c[Upward] > Level * 3 && x >= 0 && z >= 0 && x < width && z < height)
            {
                float area = MathF.Abs((b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])) / 2;
                (floors[z * width + x] ??= []).Add(((a[1] + b[1] + c[1]) / 3, area));
            }
        }

        float[] own = [.. floors.Select(Lowest)];
        var both = new float[own.Length * 2];
        for (int at = 0; at < own.Length; at++)
        {
            int x = at % width, z = at / width;
            float highest = None;
            for (int j = Math.Max(0, z - 1); j <= Math.Min(height - 1, z + 1); j++)
            {
                for (int i = Math.Max(0, x - 1); i <= Math.Min(width - 1, x + 1); i++)
                {
                    highest = MathF.Max(highest, own[j * width + i]);
                }
            }

            (both[at * 2], both[at * 2 + 1]) = (own[at], highest);
        }

        return MemoryMarshal.AsBytes(both.AsSpan()).ToArray();
    }

    private static float Lowest(List<(float Y, float Area)>? floors)
    {
        float covered = 0;
        foreach (var (y, area) in (floors ?? []).OrderBy(floor => floor.Y))
        {
            covered += area;
            if (covered >= Least)
            {
                return y;
            }
        }

        return None;
    }

    // Rock, earth, water, ice and lava, as isGround in LowView has them
    private static bool IsRock(float kind) => (int)MathF.Floor(kind + .5f) is 0 or 2 or 5 or 19 or 20 or 21 or 25 or 28 or (>= 34 and <= 37) or 41;
}
