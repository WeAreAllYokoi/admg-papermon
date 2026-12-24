// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>
/// Reads the Pokémon Center's healing machine while it works: how many balls are in it, what one looks like now, and its screen
/// (src/field_effect.c, FldEff_PokecenterHeal).
/// </summary>
internal sealed class HealMachine
{
    private const int Sprites = 64, ObjTiles = 0x10000, BallSize = 8, ScreenWidth = 32, ScreenHeight = 16;
    private readonly uint _sprites, _palettes, _ball, _screen;

    public HealMachine(ExpansionGame game)
    {
        game.Symbols.TryGetAddress("gSprites", out _sprites);
        game.Symbols.TryGetAddress("gPlttBufferFaded", out _palettes);
        game.Symbols.TryGetAddress("SpriteCB_PokeballGlow", out _ball);
        game.Symbols.TryGetAddress("SpriteCB_PokecenterMonitor", out _screen);
    }

    /// <summary>The machine now, or null when it isn't working. Game thread.</summary>
    public Healing? Read()
    {
        if (_sprites == 0 || _palettes == 0 || _ball == 0)
        {
            return null;
        }

        int balls = 0, level = 0;
        byte[]? ball = null;
        PosePicture? screen = null;
        for (int i = 0; i < Sprites; i++)
        {
            var sprite = SpriteView.ElementAt(_sprites, i);
            uint mover = sprite.InUse == 0 ? 0 : sprite.Callback & ~1u;
            if (mover != 0 && mover == (_ball & ~1u))
            {
                balls++;
                ball ??= Picture(sprite.Oam.Address, BallSize, BallSize);
            }
            else if (mover != 0 && mover == (_screen & ~1u) && sprite.Invisible == 0)
            {
                // Kanto's screen has a frame around its lit part; Hoenn's is all lit, and put together from parts
                screen = sprite.SubspriteTables == 0
                    ? new PosePicture(ScreenWidth, ScreenHeight, Picture(sprite.Oam.Address, ScreenWidth, ScreenHeight), (3, 1, 24, 13))
                    : new PosePicture(24, ScreenHeight, Joined(sprite), (0, 0, 24, ScreenHeight));
                level = Guest.Memory.Read16(Guest.Memory.Read32(sprite.Anims + sprite.AnimNum * 4u) + sprite.AnimCmdIndex * 4u);
            }
        }

        return ball is null && screen is null ? null : new Healing(balls, ball, screen, Math.Clamp(level, 0, 3) / 3f);
    }

    // Two halves, each 16 pixels and then 8 pixels wide (sSubsprites_PokecenterMonitor)
    private byte[] Joined(SpriteView sprite)
    {
        var whole = new byte[24 * ScreenHeight * 4];
        var table = new SubspriteTableView(sprite.SubspriteTables);
        for (uint i = 0; i < table.SubspriteCount; i++)
        {
            uint at = table.Subsprites + i * 4;
            int bits = Guest.Memory.Read16(at + 2), width = (bits & 3) == 1 ? 16 : 8, left = (sbyte)Guest.Memory.Read8(at) + 12, top = (sbyte)Guest.Memory.Read8(at + 1) + 8;
            byte[] part = Picture(sprite.Oam.Address, width, 8, bits >> 4 & 0x3FF);
            for (int y = 0; y < 8 && left >= 0 && left + width <= 24 && top >= 0 && top + y < ScreenHeight; y++)
            {
                part.AsSpan(y * width * 4, width * 4).CopyTo(whole.AsSpan(((top + y) * 24 + left) * 4));
            }
        }

        return whole;
    }

    private byte[] Picture(uint oam, int width, int height, int first = 0)
    {
        int third = Guest.Memory.Read16(oam + 4) + first;
        var tiles = Guest.Memory.Vram[ObjTiles..];
        var pixels = new uint[width * height];
        for (int y = 0; y < height; y++)
        {
            for (int x = 0; x < width; x++)
            {
                int at = (((third & 0x3FF) + y / 8 * (width / 8) + x / 8) * 32 + y % 8 * 4 + x % 8 / 2) & 0x7FFF, ink = tiles[at] >> x % 2 * 4 & 15;
                if (ink != 0)
                {
                    int colour = Guest.Memory.Read16(_palettes + 0x200 + (uint)((third >> 12) * 32 + ink * 2));
                    pixels[y * width + x] = Widen(colour) | Widen(colour >> 5) << 8 | Widen(colour >> 10) << 16 | 0xFF000000;
                }
            }
        }

        return MemoryMarshal.AsBytes(pixels.AsSpan()).ToArray();
    }

    private static uint Widen(int channel) => (uint)(((channel & 31) * 255 + 15) / 31);
}

/// <summary>The scenery's mosaic, which the game pulses when a poisoned party takes a step (src/fldeff_misc.c).</summary>
internal sealed class PoisonPulse
{
    private const uint Mosaic = 0x4C;
    private readonly uint _registers;

    public PoisonPulse(ExpansionGame game) => game.Symbols.TryGetAddress("sGpuRegBuffer", out _registers);

    /// <summary>How many extra pixels each block takes, 0 with no pulse. Game thread.</summary>
    public int Read() => _registers == 0 ? 0 : Guest.Memory.Read16(_registers + Mosaic) & 15;
}
