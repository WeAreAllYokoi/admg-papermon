// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace PapermonField;

/// <summary>A map's blocks as the game keeps them: the block, whether it's solid, and its level.</summary>
internal sealed record MapGrid(int Width, int Height, ushort[] Cells)
{
    public CellRect Everything => new(0, 0, Width, Height);
}

/// <summary>A block the game puts on a map while it's played: where, and which.</summary>
internal readonly record struct BlockChange(int X, int Y, ushort Block, bool Solid);

/// <summary>Changed blocks near each other, and the cells around them that are built again.</summary>
internal sealed record Cluster(string Key, CellRect Cells);

/// <summary>
/// The changes the game makes to a map's blocks while it's played, and how a changed map is told apart. The setup and the game window
/// use the same clusters, so what the setup built is found by its key.
/// </summary>
internal static class MapChanges
{
    // A wall or a shadow reaches this far into the cells beside its own
    public const int Margin = 2;
    public const int Block = 0x3FF;
    private const int BlockAndSolid = 0xFFF, Solid = 0xC00;

    /// <summary>What a changed cell is told apart by. Its level never changes.</summary>
    public static int Look(ushort cell) => (cell & Block) | ((cell & Solid) != 0 ? 0x400 : 0);

    /// <summary>The clusters of blocks that aren't what the map has by itself.</summary>
    /// <param name="own">The map's own blocks.</param>
    /// <param name="now">The blocks it has now.</param>
    /// <param name="tilesets">The tilesets it has now, when they aren't its own. Then all of it is one cluster.</param>
    /// <param name="skip">Whether a cell, by its place in the grid, is left out.</param>
    public static List<Cluster> Compare(MapGrid own, ReadOnlySpan<ushort> now, string? tilesets = null, Func<int, bool>? skip = null)
    {
        if (tilesets is not null)
        {
            return [new Cluster(Hash(tilesets + ":" + Looks(now)), own.Everything)];
        }

        var groups = new List<(CellRect Cells, List<int> Changed)>();
        for (int i = 0; i < own.Cells.Length; i++)
        {
            if (Look(own.Cells[i]) == Look(now[i]) || skip?.Invoke(i) == true)
            {
                continue;
            }

            int x = i % own.Width, z = i / own.Width;
            var merged = (Cells: new CellRect(x - Margin, z - Margin, x + Margin + 1, z + Margin + 1), Changed: new List<int> { i });

            // Joining two groups can bring their cells up to a third
            for (int g = groups.Count - 1; g >= 0; g--)
            {
                if (groups[g].Cells.Meets(merged.Cells))
                {
                    merged.Cells = merged.Cells.With(groups[g].Cells);
                    merged.Changed.AddRange(groups[g].Changed);
                    groups.RemoveAt(g);
                    g = groups.Count;
                }
            }

            groups.Add(merged);
        }

        var found = new List<Cluster>();
        foreach (var (cells, changed) in groups)
        {
            var text = new StringBuilder();
            foreach (int i in changed.Order())
            {
                text.Append(CultureInfo.InvariantCulture, $"{i}:{Look(now[i])},");
            }

            found.Add(new Cluster(Hash(text.ToString()), cells));
        }

        return found;
    }

    /// <summary>Names a square of a floor that the game puts together from squares, by the blocks it has.</summary>
    public static string SquareKey(ReadOnlySpan<ushort> cells) => Hash("square:" + Looks(cells));

    private static string Looks(ReadOnlySpan<ushort> cells)
    {
        var text = new StringBuilder();
        foreach (ushort cell in cells)
        {
            text.Append(CultureInfo.InvariantCulture, $"{Look(cell)},");
        }

        return text.ToString();
    }

    private static string Hash(string text) => Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(text)))[..20];

    /// <summary>A grid with some of its blocks set as the game sets them, which leaves their level alone.</summary>
    public static ushort[] Set(ushort[] cells, int width, IEnumerable<BlockChange> changes)
    {
        ushort[] now = [.. cells];
        foreach (var c in changes)
        {
            int at = c.Y * width + c.X;
            now[at] = (ushort)((now[at] & ~BlockAndSolid) | c.Block | (c.Solid ? Solid : 0));
        }

        return now;
    }
}
