// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>Finds where each square of a changed map was before, from the two maps alone.</summary>
internal static class MovedSquares
{
    // How far a square can have moved each way, how much around it is compared, and how much more its own block counts than one beside it
    private const int Farthest = 24, Around = 2, Own = 6;

    // In the sea or on a long cliff many moves are equal that close by. More is compared then.
    private static readonly int[] Wider = [8, 24];

    /// <summary>
    /// For each square, the place in <paramref name="before"/> it came from, or -1. It's the move that the squares around it agree on most,
    /// then those further away, and the shortest of those that are equal, so what a mod puts in new goes with the ground around it.
    /// </summary>
    public static int[] Find(MapGrid before, MapGrid now)
    {
        int width = now.Width, height = now.Height;
        var from = new int[width * height];
        var best = new int[width * height];
        var beyond = new int[width * height * Wider.Length];
        Array.Fill(from, -1);
        var same = new int[(width + 1) * (height + 1)];
        var moves = from x in Enumerable.Range(-Farthest, Farthest * 2 + 1)
                    from z in Enumerable.Range(-Farthest, Farthest * 2 + 1)
                    orderby Math.Abs(x) + Math.Abs(z), x, z
                    select (X: x, Z: z);
        foreach (var move in moves)
        {
            // Sums from the corner, so that any rectangle takes four of them
            for (int z = 0; z < height; z++)
            {
                for (int x = 0; x < width; x++)
                {
                    same[(z + 1) * (width + 1) + x + 1] = same[z * (width + 1) + x + 1] + same[(z + 1) * (width + 1) + x] - same[z * (width + 1) + x] + Same(x, z);
                }
            }

            for (int z = Math.Max(0, move.Z); z < height && z - move.Z < before.Height; z++)
            {
                for (int x = Math.Max(0, move.X); x < width && x - move.X < before.Width; x++)
                {
                    int at = z * width + x, score = Agreeing(x, z, Around) + Own * Same(x, z);
                    if (score > 0 && score >= best[at] && (score > best[at] || IsBetterBeyond(x, z)))
                    {
                        best[at] = score;
                        from[at] = (z - move.Z) * before.Width + x - move.X;
                        for (int i = 0; i < Wider.Length; i++)
                        {
                            beyond[at * Wider.Length + i] = Agreeing(x, z, Wider[i]);
                        }
                    }
                }
            }

            // How many squares up to this far around one made the move too
            int Agreeing(int x, int z, int around)
            {
                int left = Math.Max(0, x - around), right = Math.Min(width, x + around + 1), top = Math.Max(0, z - around), bottom = Math.Min(height, z + around + 1);
                return same[bottom * (width + 1) + right] - same[top * (width + 1) + right] - same[bottom * (width + 1) + left] + same[top * (width + 1) + left];
            }

            bool IsBetterBeyond(int x, int z)
            {
                for (int i = 0; i < Wider.Length; i++)
                {
                    int more = Agreeing(x, z, Wider[i]) - beyond[(z * width + x) * Wider.Length + i];
                    if (more != 0)
                    {
                        return more > 0;
                    }
                }

                return false;
            }

            int Same(int x, int z)
            {
                int oldX = x - move.X, oldZ = z - move.Z;
                return oldX >= 0 && oldZ >= 0 && oldX < before.Width && oldZ < before.Height && before.Cells[oldZ * before.Width + oldX] == now.Cells[z * width + x] ? 1 : 0;
            }
        }

        return from;
    }
}
