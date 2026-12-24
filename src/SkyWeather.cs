// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>What the game's weather puts over the field: a screenful of its sprites, ready to blend, and how much it dims the rest.</summary>
/// <param name="Pixels">240 by 160 pixels, with their colours already multiplied by how much of them shows. Null when nothing falls.</param>
internal sealed record Sky(byte[]? Pixels, float Light)
{
    public static readonly Sky Clear = new(null, 1);
}

/// <summary>
/// Reads the weather's own sprites (rain, fog, ash, snow, sand, clouds, bubbles) as the game places them on its screen. Papermon
/// draws its engine's weather flat over the finished picture too.
/// </summary>
internal sealed class SkyWeather
{
    public const int Width = 240, Height = 160;
    private const int Sprites = 64, ObjTiles = 0x10000, MiddleShade = 16;

    // The functions that move weather sprites (src/field_weather_effect.c), and whether the sprites are see-through
    private static readonly Dictionary<string, bool> Movers = new()
    {
        ["UpdateRainSprite"] = false, ["UpdateSnowflakeSprite"] = false, ["UpdateBubbleSprite"] = false, ["UpdateAshSprite"] = true,
        ["UpdateCloudSprite"] = true, ["FogHorizontalSpriteCallback"] = true, ["UpdateFogDiagonalSprite"] = true, ["UpdateSandstormSprite"] = true,
        ["UpdateSandstormSwirlSprite"] = true, ["WaitSandSwirlSpriteEntrance"] = true,
    };

    private static readonly (int W, int H)[] Sizes =
        [(8, 8), (16, 16), (32, 32), (64, 64), (16, 8), (32, 8), (32, 16), (64, 32), (8, 16), (8, 32), (16, 32), (32, 64)];

    private readonly Dictionary<uint, bool> _movers = [];
    private readonly uint _sprites, _weather, _shades, _palettes;

    public SkyWeather(ExpansionGame game)
    {
        foreach (var (name, clear) in Movers)
        {
            if (game.Symbols.TryGetAddress(name, out uint at))
            {
                _movers[at & ~1u] = clear;
            }
        }

        game.Symbols.TryGetAddress("gSprites", out _sprites);
        game.Symbols.TryGetAddress("gWeather", out _weather);
        game.Symbols.TryGetAddress("sDarkenedContrastColorMaps", out _shades);
        // These have the time of day in them
        game.Symbols.TryGetAddress("gPlttBufferFaded", out _palettes);
    }

    /// <summary>The weather now. Game thread.</summary>
    public Sky Read()
    {
        if (_sprites == 0 || _weather == 0 || _palettes == 0)
        {
            return Sky.Clear;
        }

        var weather = new WeatherView(_weather);
        int shade = weather.ColorMapIndex;
        float light = shade > 0 && _shades != 0 ? Guest.Memory.Read8(_shades + (uint)((shade - 1) * 32 + MiddleShade)) / (float)MiddleShade : 1;
        float show = Math.Min(1, weather.CurrBlendEVA / 16f), under = Math.Min(1, weather.CurrBlendEVB / 16f);
        uint[]? screen = null;

        // Sprites earlier in the table are in front of later ones
        for (int i = Sprites - 1; i >= 0; i--)
        {
            var sprite = SpriteView.ElementAt(_sprites, i);
            if (sprite.InUse != 0 && sprite.Invisible == 0 && _movers.TryGetValue(sprite.Callback & ~1u, out bool clear))
            {
                screen ??= new uint[Width * Height];
                Draw(screen, sprite.Oam.Address, clear ? show : 1, clear ? 1 - under : 1);
            }
        }

        return screen is null && light == 1 ? Sky.Clear : new Sky(screen is null ? null : MemoryMarshal.AsBytes(screen.AsSpan()).ToArray(), light);
    }

    private void Draw(uint[] screen, uint oam, float show, float hide) =>
        Draw(screen, Guest.Memory.Read16(oam), Guest.Memory.Read16(oam + 2), Guest.Memory.Read16(oam + 4), show, hide);

    private void Draw(uint[] screen, int first, int second, int third, float show, float hide)
    {
        var (w, h) = Sizes[Math.Min(first >> 14, 2) * 4 + (second >> 14)];
        int left = (second & 0x1FF) >= Width ? (second & 0x1FF) - 512 : second & 0x1FF, top = (first & 0xFF) >= Height ? (first & 0xFF) - 256 : first & 0xFF;
        var tiles = Guest.Memory.Vram[ObjTiles..];
        Span<uint> inks = stackalloc uint[16];
        for (uint ink = 1; ink < 16; ink++)
        {
            int colour = Guest.Memory.Read16(_palettes + 0x200 + (uint)(third >> 12) * 32 + ink * 2);
            inks[(int)ink] = Part(colour, show) | Part(colour >> 5, show) << 8 | Part(colour >> 10, show) << 16 | (uint)(hide * 255 + .5f) << 24;
        }

        for (int y = Math.Max(0, -top); y < h && top + y < Height; y++)
        {
            for (int x = Math.Max(0, -left); x < w && left + x < Width; x++)
            {
                int px = (second & 0x1000) != 0 ? w - 1 - x : x, py = (second & 0x2000) != 0 ? h - 1 - y : y;
                int at = (((third & 0x3FF) + py / 8 * (w / 8) + px / 8) * 32 + py % 8 * 4 + px % 8 / 2) & 0x7FFF;
                int ink = tiles[at] >> px % 2 * 4 & 15;
                if (ink != 0)
                {
                    screen[(top + y) * Width + left + x] = inks[ink];
                }
            }
        }
    }

    private static uint Part(int channel, float show) => (uint)((channel & 31) / 31f * show * 255 + .5f);
}

/// <summary>How far the player sees in a dark cave or the Battle Pyramid.</summary>
internal sealed class CaveLight
{
    private const uint MiddleLine = 80;
    private readonly uint _save, _lines;
    private readonly PyramidFloor _pyramid;

    public CaveLight(ExpansionGame game, PyramidFloor pyramid)
    {
        _pyramid = pyramid;
        game.Symbols.TryGetAddress("gSaveBlock1Ptr", out _save);
        game.Symbols.TryGetAddress("gScanlineEffectRegBuffers", out _lines);
    }

    /// <summary>The radius of the lit circle in game pixels, as wide as the game draws it now, or below 0 with no darkness. Game thread.</summary>
    public float Read()
    {
        if (_save == 0 || _lines == 0 || Guest.Memory.Read32(_save) is not (> 0 and var save) 
            || (new SaveBlock1View(save).FlashLevel == 0 && !_pyramid.Dark))
        {
            return -1;
        }

        // Each line of the screen has the circle's left and right edges on it
        int edges = Guest.Memory.Read16(_lines + MiddleLine * 2);
        return Math.Max(0, (edges & 0xFF) - (edges >> 8)) / 2f;
    }
}
