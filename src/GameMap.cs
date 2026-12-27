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
internal sealed record GameMap
{
    public required uint Id { get; init; }

    /// <summary>The game's name for it, or null for a mod's own map.</summary>
    public required string? Name { get; init; }

    /// <summary>The name of a mod's own map, or null for the game's.</summary>
    public required ContentKey? Key { get; init; }

    public required int MapType { get; init; }

    public required bool IsFrlg { get; init; }

    public required uint LayoutId { get; init; }

    public required uint LayoutAddress { get; init; }

    public required int Width { get; init; }

    public required int Height { get; init; }

    public required uint PrimaryTileset { get; init; }

    public required uint SecondaryTileset { get; init; }

    public required uint Events { get; init; }

    public required uint Connections { get; init; }

    public required uint Scripts { get; init; }

    /// <summary>A map as it is now. Game thread.</summary>
    public static GameMap Of(MapInfo map)
    {
        var header = new MapHeaderView(map.HeaderAddress);
        return new GameMap
        {
            Id = map.Id.Value,
            Name = map.Name,
            Key = map.Key,
            MapType = map.MapType,
            IsFrlg = map.IsFrlg,
            LayoutId = map.LayoutId,
            LayoutAddress = map.LayoutAddress,
            Width = map.Width,
            Height = map.Height,
            PrimaryTileset = map.PrimaryTileset,
            SecondaryTileset = map.SecondaryTileset,
            Events = header.Events,
            Connections = header.Connections,
            Scripts = header.MapScripts,
        };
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
