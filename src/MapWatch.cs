// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Diagnostics;
using System.Runtime.InteropServices;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;
using EmeraldExpansion.Sdk.Maps;

namespace PapermonField;

/// <summary>The blocks the game has now on the map being played, without the border it keeps around them.</summary>
/// <param name="Key">The map, by the name the game window knows it by.</param>
/// <param name="Own">The blocks the map has by itself.</param>
/// <param name="Now">The blocks it has now, which can be more: a floor of the Battle Pyramid is put together from squares.</param>
/// <param name="Tilesets">The tilesets it has now, when they aren't its own.</param>
/// <param name="Since">When it became like this, in <see cref="Stopwatch"/> ticks.</param>
internal sealed record LiveGrid(string Key, MapGrid Own, MapGrid Now, (uint First, uint Second)? Tilesets, long Since)
{
    public bool SameSize => Own.Width == Now.Width && Own.Height == Now.Height;

    public TimeSpan Age => Stopwatch.GetElapsedTime(Since);
}

/// <summary>
/// Follows the blocks of the map being played. Scripts, switches and the player's own steps change them in the game's memory
/// (<c>gBackupMapLayout</c>, src/fieldmap.c), and never in the map itself.
/// </summary>
internal sealed class MapWatch(ExpansionGame game)
{
    // The game keeps the blocks around a map with it: 7 to the left and above, 8 to the right and 7 below
    private const int Before = 7, Across = 15, Down = 14, Largest = 1 << 16;
    private ushort[] _seen = [];
    private uint _map = uint.MaxValue, _layout;
    private string _key = "";
    private MapGrid? _own;
    private MapInfo? _info;
    private LiveGrid? _grid;

    /// <summary>The blocks now, the same object until one changes, or null when no map is loaded. Game thread.</summary>
    public LiveGrid? Read()
    {
        if (!game.Symbols.TryGetAddress("gBackupMapLayout", out uint live) || !game.Symbols.TryGetAddress("gMapHeader", out uint header)
            || !Guest.Memory.TryGetSpan(live, 12, out var size))
        {
            return null;
        }

        var parts = MemoryMarshal.Cast<byte, int>(size);
        int width = parts[0], height = parts[1];
        uint at = (uint)parts[2], layout = new MapHeaderView(header).MapLayout;
        if (width <= Across || height <= Down || (long)width * height > Largest || layout == 0
            || !Guest.Memory.TryGetSpan(at, width * height * 2, out var bytes) || !game.Maps.TryGet(game.Location.Map, out var map))
        {
            return null;
        }

        var cells = MemoryMarshal.Cast<byte, ushort>(bytes);
        bool other = map.Id.Value != _map;
        if (!other && layout == _layout && cells.SequenceEqual(_seen))
        {
            return _grid;
        }

        if (other || _own is null || _info is null)
        {
            (_map, _info, _key) = (map.Id.Value, map, GameExport.WorldKey(map.Name, map.Key));
            _own = new MapGrid(map.Width, map.Height, game.Maps.ReadCells(map));
        }

        (_seen, _layout) = (cells.ToArray(), layout);
        var now = new MapGrid(width - Across, height - Down, new ushort[(width - Across) * (height - Down)]);
        for (int z = 0; z < now.Height; z++)
        {
            cells.Slice((z + Before) * width + Before, now.Width).CopyTo(now.Cells.AsSpan(z * now.Width));
        }

        var view = new MapLayoutView(layout);
        bool same = view.PrimaryTileset == _info.PrimaryTileset && view.SecondaryTileset == _info.SecondaryTileset;
        return _grid = new LiveGrid(_key, _own, now, same ? null : (view.PrimaryTileset, view.SecondaryTileset), Stopwatch.GetTimestamp());
    }
}
