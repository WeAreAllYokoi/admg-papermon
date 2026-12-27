// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi.Content;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;
using EmeraldExpansion.Sdk.Maps;

namespace PapermonField;

/// <summary>
/// Where a map's parts are in the game's memory, as it was when this was read. A mod's change gives a map new parts and leaves the old ones
/// where they are, but writes the new addresses over the old in the map's header, which <see cref="MapInfo"/> reads each time.
/// </summary>
/// <param name="Name">The game's name for it, or null for a mod's own map.</param>
/// <param name="Key">The name of a mod's own map, or null for the game's.</param>
internal sealed record GameMap(uint Id, string? Name, ContentKey? Key, int MapType, bool IsFrlg, uint LayoutId, uint LayoutAddress, int Width, int Height,
    uint PrimaryTileset, uint SecondaryTileset, uint Events, uint Connections, uint Scripts)
{
    /// <summary>A map as it is now. Game thread.</summary>
    public static GameMap Of(MapInfo map)
    {
        var header = new MapHeaderView(map.HeaderAddress);
        return new GameMap(map.Id.Value, map.Name, map.Key, map.MapType, map.IsFrlg, map.LayoutId, map.LayoutAddress, map.Width, map.Height, map.PrimaryTileset,
            map.SecondaryTileset, header.Events, header.Connections, header.MapScripts);
    }

    /// <summary>Its blocks, as <see cref="GameMaps.ReadCells"/> gives them. Game thread.</summary>
    public ushort[] ReadCells()
    {
        uint at = new MapLayoutView(LayoutAddress).Map;
        var cells = new ushort[Width * Height];
        for (int i = 0; i < cells.Length; i++)
        {
            cells[i] = Guest.Memory.Read16(at + (uint)i * 2);
        }

        return cells;
    }
}
