// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using static PapermonField.FieldPieces;

namespace PapermonField;

/// <summary>Finds which of many cells, none of them on another, are near a place.</summary>
internal sealed class Nearby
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
