// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>A door's cell as the game draws it while it opens or closes: the entries of its tiles, and the ones above it when it's two high.</summary>
internal sealed record MovingDoor(int X, int Y, ushort[] Lower, ushort[]? Upper);

/// <summary>
/// Finds a door that's opening or closing. The game keeps the frames of its doors in the last tiles of the map's, which nothing
/// else uses (src/field_door.c), and puts them on the map's lowest layer. Johto's doors that are one block wide have eight
/// other tiles, which nothing else uses outdoors.
/// </summary>
internal sealed class DoorWatch(ExpansionGame game)
{
    private const int FirstDoorTile = 1008, FirstJohtoDoorTile = 434, JohtoDoorTiles = 8, Ring = 32;

    /// <summary>The door moving now, if any. Game thread.</summary>
    /// <param name="johto">Whether the map is one of Johto's towns or routes.</param>
    public MovingDoor? Read(bool johto)
    {
        if (!game.Symbols.TryGetAddress("gOverworldTilemapBuffer_Bg3", out uint pointer) || Guest.Memory.Read32(pointer) is not (> 0 and var buffer)
            || !Guest.Memory.TryGetSpan(buffer, Ring * Ring * 2, out var bytes))
        {
            return null;
        }

        var map = System.Runtime.InteropServices.MemoryMarshal.Cast<byte, ushort>(bytes);
        for (int row = Ring - 2; row >= 0; row -= 2)
        {
            for (int column = 0; column < Ring; column += 2)
            {
                if (!IsDoor(map, row, column, johto) || game.Presentation.Camera.TryRead(out _) is not { } camera)
                {
                    continue;
                }

                // The layer is a ring of 16 by 16 blocks that starts at the camera's own; a two-high door has its other half above
                int x = camera.PosX + ((column - camera.XTileOffset) & (Ring - 1)) / 2, y = camera.PosY + ((row - camera.YTileOffset) & (Ring - 1)) / 2;
                int below = (row + 2) & (Ring - 1), above = (row - 2) & (Ring - 1);
                if (IsDoor(map, below, column, johto))
                {
                    return new MovingDoor(x - 7, y - 6, Block(map, below, column), Block(map, row, column));
                }

                return new MovingDoor(x - 7, y - 7, Block(map, row, column), IsDoor(map, above, column, johto) ? Block(map, above, column) : null);
            }
        }

        return null;
    }

    private static bool IsDoor(ReadOnlySpan<ushort> map, int row, int column, bool johto) => (map[row * Ring + column] & 0x3FF) is var tile
        && (tile >= FirstDoorTile || (johto && tile is >= FirstJohtoDoorTile and < FirstJohtoDoorTile + JohtoDoorTiles));

    private static ushort[] Block(ReadOnlySpan<ushort> map, int row, int column) =>
        [map[row * Ring + column], map[row * Ring + column + 1], map[(row + 1) * Ring + column], map[(row + 1) * Ring + column + 1]];
}
