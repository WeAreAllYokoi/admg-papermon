// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>What the game's weather puts over the field: its sprites, ready to blend, and how it lights the rest.</summary>
/// <remarks>Each picture is 240 by 160 pixels, with their colours already multiplied by how much of them shows, or null.</remarks>
/// <param name="Front">What falls in front of the characters.</param>
/// <param name="Fog">What goes behind them.</param>
/// <param name="Light">What each colour of the picture is multiplied by: below 1 in rain, above 1 in a drought.</param>
internal sealed record Sky(byte[]? Front, byte[]? Fog, (float R, float G, float B) Light)
{
    public static readonly Sky Clear = new(null, null, (1, 1, 1));

    /// <summary><see cref="Light"/>, but in a storm as it is between two flashes of lightning.</summary>
    public (float R, float G, float B) Calm { get; init; } = (1, 1, 1);

    /// <summary>Whether it's a drought that the game shows as bright by night as by day.</summary>
    public bool Drought { get; init; }

    /// <summary>What the low view shows instead of the pictures.</summary>
    public SkyAhead Ahead { get; init; } = SkyAhead.Fair;
}

/// <summary>
/// Reads the weather's own sprites (rain, fog, ash, snow, sand, bubbles) as the game places them on its screen. Papermon
/// draws its engine's weather flat over the finished picture. Here the fog leaves the characters out.
/// </summary>
internal sealed class SkyWeather
{
    public const int Width = 240, Height = 160;
    private const int Sprites = 64, ObjTiles = 0x10000, MiddleShade = 16, CharacterPriority = 2;

    // The shade of rain. A storm's lightning goes up from there
    private const int RainShade = 3;

    // The drought's tables have 16 shades of each colour, 4096 in all. This is where the middle grey is
    private const uint DroughtTable = 0x2000, DroughtMiddle = 0x888 * 2;

    // The functions that move weather sprites (src/field_weather_effect.c), and whether the sprites are see-through. The
    // clouds of sunny weather aren't here: the game draws those behind nearly everything, and they show in little but water.
    private static readonly Dictionary<string, bool> Movers = new()
    {
        ["UpdateRainSprite"] = false, ["UpdateSnowflakeSprite"] = false, ["UpdateBubbleSprite"] = false, ["UpdateAshSprite"] = true,
        ["FogHorizontalSpriteCallback"] = true, ["UpdateFogDiagonalSprite"] = true, ["UpdateSandstormSprite"] = true,
        ["UpdateSandstormSwirlSprite"] = true, ["WaitSandSwirlSpriteEntrance"] = true, ["UpdateLeafSprite"] = false,
    };

    private static readonly (int W, int H)[] Sizes =
        [(8, 8), (16, 16), (32, 32), (64, 64), (16, 8), (32, 8), (32, 16), (64, 32), (8, 16), (8, 32), (16, 32), (32, 64)];

    private readonly Dictionary<uint, bool> _movers = [];
    private readonly uint _sprites, _weather, _shades, _drought, _palettes;
    private readonly WeatherNow _now;

    public SkyWeather(ExpansionGame game)
    {
        _now = new WeatherNow(game);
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
        game.Symbols.TryGetAddress("sDroughtWeatherColors", out _drought);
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
        var light = Light(shade);
        float show = Math.Min(1, weather.CurrBlendEVA / 16f), under = Math.Min(1, weather.CurrBlendEVB / 16f);
        uint[]? front = null, fog = null;

        // Sprites earlier in the table are in front of later ones
        for (int i = Sprites - 1; i >= 0; i--)
        {
            var sprite = SpriteView.ElementAt(_sprites, i);
            if (sprite.InUse != 0 && sprite.Invisible == 0 && _movers.TryGetValue(sprite.Callback & ~1u, out bool clear))
            {
                // Underwater, bubbles go in front of the characters and the haze behind them
                ref var screen = ref (Guest.Memory.Read16(sprite.Oam.Address + 4) >> 10 & 3) >= CharacterPriority ? ref fog : ref front;
                screen ??= new uint[Width * Height];
                Draw(screen, sprite.Oam.Address, clear ? show : 1, clear ? 1 - under : 1);
            }
        }

        var ahead = _now.Read(light);
        var calm = shade > RainShade && (WeatherNow.HasLightning(weather.CurrWeather) || WeatherNow.HasLightning(weather.NextWeather)) ? Light(RainShade) : light;
        return front is null && fog is null && shade == 0 && ahead == SkyAhead.Fair ? Sky.Clear
            : new Sky(Bytes(front), Bytes(fog), light) { Drought = shade < 0 && !_now.IsDroughtDark, Ahead = ahead, Calm = calm };

        static byte[]? Bytes(uint[]? screen) => screen is null ? null : MemoryMarshal.AsBytes(screen.AsSpan()).ToArray();
    }

    // What the game's own table for this weather makes of the middle grey
    private (float R, float G, float B) Light(int shade)
    {
        if (shade > 0 && _shades != 0)
        {
            float dark = Guest.Memory.Read8(_shades + (uint)((shade - 1) * 32 + MiddleShade)) / (float)MiddleShade;
            return (dark, dark, dark);
        }

        if (shade < 0 && _drought != 0)
        {
            int bright = Guest.Memory.Read16(_drought + (uint)(-shade - 1) * DroughtTable + DroughtMiddle);
            return ((bright & 31) / (float)MiddleShade, (bright >> 5 & 31) / (float)MiddleShade, (bright >> 10 & 31) / (float)MiddleShade);
        }

        return (1, 1, 1);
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
