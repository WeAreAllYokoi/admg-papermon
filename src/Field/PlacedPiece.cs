// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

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

    /// <summary>Every cell that the piece shows changed, when the game may have changed only some of them. Each cell is one of its own.</summary>
    public CellRect[] Changed { get; init; } = [];

    /// <summary>
    /// The cells whose first line the piece has fronts for. A flat block brings none. Where the block behind is one that the piece shows
    /// changed, the front there is that block's.
    /// </summary>
    public CellRect[] Opening => Flat ? [] : Changed.Length == 0 ? Cells : [.. Cells.Except(Changed.Select(c => c.Moved(0, 1)))];
}
