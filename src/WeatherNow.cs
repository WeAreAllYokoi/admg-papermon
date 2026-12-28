// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>What the low view's sky is heading for.</summary>
/// <param name="Sky">How the weather looks.</param>
/// <param name="Speed">How fast its clouds drift, where 1 is a fair day's speed.</param>
/// <param name="Flash">How bright lightning is, from 0 to 1.</param>
/// <param name="HasBolt">Whether this lightning shows a bolt.</param>
/// <param name="IsFlat">Whether the game's own pictures of the weather are still shown, because nothing here draws them.</param>
internal sealed record SkyAhead(Heavens Sky, float Speed, float Flash, bool HasBolt, bool IsFlat)
{
    public static readonly SkyAhead Fair = new(new(), 1, 0, false, false);
}

/// <summary>Finds out which weather the game has and how it looks: as a mod described it, else as we do, else by how the game lights it.</summary>
internal sealed class WeatherNow
{
    private const string DarkDrought = "OW_DROUGHT_DARK_AT_NIGHT";

    // After how many frames without word from the weather its lightning is over: a new map says nothing until it fades in
    private const int Old = 4;
    private readonly GameWeather? _game;
    private readonly uint _weather;
    private readonly Dictionary<uint, (Heavens Sky, float Speed, bool Falls, bool HasBolts)?> _described = [];
    private WeatherState _state;
    private int _age = Old;

    public WeatherNow(ExpansionGame game)
    {
        if (!game.Symbols.TryGetAddress("gWeather", out _weather))
        {
            return;
        }

        try
        {
            _game = game.Weather;
            bool canAsk = game.Config.Options.Contains(DarkDrought);
            game.Functions.HookReturn("Task_WeatherMain", context =>
            {
                (_state, _age) = (_game.Query(context), 0);
                if (_state.Current == (uint)FieldWeather.Drought && canAsk)
                {
                    IsDroughtDark = game.Config.Current(context, DarkDrought) != 0;
                }
            });
        }
        catch (Exception error) when (error is InvalidOperationException or NotSupportedException or ArgumentException)
        {
            // An older build, whose lightning can't be told from its other colours
        }
    }

    /// <summary>Whether a drought keeps the night dark. Builds without that option show it as bright as day.</summary>
    public bool IsDroughtDark { get; private set; }

    /// <summary>The weather now. Game thread.</summary>
    /// <param name="light">What the game multiplies its colours by.</param>
    public SkyAhead Read((float R, float G, float B) light)
    {
        if (_weather == 0)
        {
            return SkyAhead.Fair;
        }

        var weather = new WeatherView(_weather);
        // The sky starts to change when the weather does, not when its last drop has fallen
        uint showing = weather.WeatherChangeComplete ? weather.CurrWeather : weather.NextWeather;
        // A storm that's ending can still flash, but not in a sky that's clearing
        bool flashes = _age < Old && HasLightning(showing);
        _age = Math.Min(_age + 1, Old);
        var (flash, isLong) = flashes ? (_state.Lightning, _state.IsLongFlash) : (0, false);
        if (Described(showing) is { } described)
        {
            return new(described.Sky, described.Speed, flash, isLong && described.HasBolts, !described.Falls);
        }

        return WeatherLooks.Of((int)showing) is { } own ? new(own.Sky, own.Speed, flash, isLong, false) : new(WeatherLooks.From(light), 1, 0, false, true);
    }

    public static bool HasLightning(uint weather) => weather is (uint)FieldWeather.RainThunderstorm or (uint)FieldWeather.Downpour;

    // Mods describe weathers while they load, so what's read once stays
    private (Heavens Sky, float Speed, bool Falls, bool HasBolts)? Described(uint weather)
    {
        if (_game is null)
        {
            return null;
        }

        if (!_described.TryGetValue(weather, out var known))
        {
            _described[weather] = known = _game.LookOf(weather) is { } look
                ? (Of(look), look.CloudSpeed, look.Fall != WeatherFall.None || WeatherLooks.Of((int)weather) is not null, look.ShowsBolts) : null;
        }

        return known;
    }

    private static Heavens Of(WeatherLook look)
    {
        // The SDK's clear day has a fifth of the sky covered. Here that's a half, and from there the clouds close up
        const float Fair = .2f;
        float cover = look.CloudCover <= Fair ? look.CloudCover / Fair * .5f : .5f + (look.CloudCover - Fair) / (1 - Fair) * .5f;
        float bright = (look.Light.Red + look.Light.Green + look.Light.Blue) / 3;
        var sky = new Heavens
        {
            Clouds = cover, Darkness = look.CloudDarkness, Fade = look.FadeStart, FadeEnd = look.FadeEnd, Mist = look.GroundMist, Overcast = 1 - look.Sunlight,
            Light = Colour(look.Light), Falls = (Falling)look.Fall, FallAmount = look.Fall == WeatherFall.None ? 0 : look.FallAmount, FallSlant = look.FallSlant,
            FallColour = look.FallColor is { } ink ? Colour(ink) : null,
            // The land that's gone close by is behind haze, which hides the clouds as well. A picture brighter than day has the sun in it
            Veil = look.Haze is null ? 0 : Math.Clamp((26 - look.FadeEnd) / 9, 0, 1), Sun = Math.Clamp((bright - 1) * 20, 0, 1),
        };
        return look.Haze is { } haze ? sky with { Horizon = Colour(haze), HorizonShare = 1 } : sky;
    }

    private static (float R, float G, float B) Colour(WeatherTint tint) => (tint.Red, tint.Green, tint.Blue);
}
