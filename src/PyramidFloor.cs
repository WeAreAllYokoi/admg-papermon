// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>What the game gives the Battle Pyramid by itself: a small circle of light, and other colours on each floor.</summary>
internal sealed class PyramidFloor
{
    public const int Bank = 6, Inks = 16;
    private const string Floor = "MAP_BATTLE_FRONTIER_BATTLE_PYRAMID_FLOOR", Top = "MAP_BATTLE_FRONTIER_BATTLE_PYRAMID_TOP";
    private const int Floors = 7;
    private readonly ExpansionGame _game;
    private readonly uint _place, _save, _colours;
    private readonly ushort[]?[] _read = new ushort[Floors][];

    public PyramidFloor(ExpansionGame game)
    {
        _game = game;
        game.Symbols.TryGetAddress("gSaveBlock1Ptr", out _place);
        game.Symbols.TryGetAddress("gSaveBlock2Ptr", out _save);
        game.Symbols.TryGetAddress("gBattlePyramidFloor_Pal", out _colours);
    }

    /// <summary>Whether the player is on one of the Pyramid's floors or at its top, where it's always dark. Game thread.</summary>
    public bool Dark => Name is Floor or Top;

    // The place is read from the save, which isn't there yet while the game starts
    private string? Name => _place != 0 && Guest.Memory.Read32(_place) != 0 && _game.Maps.TryGet(_game.Location.Map, out var map) ? map.Name : null;

    /// <summary>The colours of the floor the player is on, the same object for the same floor, or null anywhere else. Game thread.</summary>
    public ushort[]? Read()
    {
        if (_save == 0 || _colours == 0 || Guest.Memory.Read32(_save) is not (> 0 and var save) || Name != Floor)
        {
            return null;
        }

        int floor = new SaveBlock2View(save).Frontier.CurChallengeBattleNum;
        if (floor >= Floors)
        {
            return null;
        }

        if (_read[floor] is null && Guest.Memory.TryGetSpan(_colours + (uint)(floor * Inks * 2), Inks * 2, out var bytes))
        {
            _read[floor] = MemoryMarshal.Cast<byte, ushort>(bytes).ToArray();
        }

        return _read[floor];
    }
}
