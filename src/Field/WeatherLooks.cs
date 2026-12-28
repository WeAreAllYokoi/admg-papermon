// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>What the low view shows for the game's weathers above the sea, by their number (include/constants/weather.h).</summary>
internal static class WeatherLooks
{
    private const int None = 0, SunnyClouds = 1, Sunny = 2, Rain = 3, Snow = 4, Thunderstorm = 5, FogHorizontal = 6, Ash = 7, Sandstorm = 8, FogDiagonal = 9,
        Shade = 11, Drought = 12, Downpour = 13;

    private const float Dim = .81f;

    private static readonly Heavens Fair = new(), Fog = new()
    {
        Clouds = 1, Darkness = .2f, Horizon = (.84f, .87f, .90f), HorizonShare = 1, Veil = .9f, Fade = 1.5f, FadeEnd = 14, Mist = .75f, Overcast = .88f, Light = (.94f, .95f, .97f),
    };

    private static readonly Heavens Storm = new()
    {
        Clouds = 1, Darkness = .95f, Horizon = (.47f, .53f, .62f), HorizonShare = 1, Fade = 5, FadeEnd = 27, Mist = .18f, Overcast = .97f,
        Light = (Dim * .92f, Dim * .94f, Dim), Falls = Falling.Rain, FallAmount = 1, FallSlant = .24f,
    };

    private static readonly Dictionary<int, (Heavens Sky, float Speed)> Known = new()
    {
        [None] = (Fair, 1),
        [Sunny] = (Fair, 1),
        [SunnyClouds] = (Fair with { Clouds = .62f }, 1),
        [Rain] = (new()
        {
            Clouds = 1, Darkness = .55f, Horizon = (.62f, .68f, .75f), HorizonShare = 1, Fade = 6, FadeEnd = 30, Mist = .18f, Overcast = .94f,
            Light = (Dim, Dim * 1.01f, Dim * 1.05f), Falls = Falling.Rain, FallAmount = .65f, FallSlant = .10f,
        }, 2.4f),
        [Snow] = (new()
        {
            Clouds = 1, Darkness = .12f, Horizon = (.86f, .90f, .95f), HorizonShare = 1, Veil = .25f, Fade = 6, FadeEnd = 30, Mist = .12f, Overcast = .82f,
            Light = (.95f, .97f, 1), Falls = Falling.Snow, FallAmount = .62f, FallSlant = .33f,
        }, 1),
        [Thunderstorm] = (Storm, 3.4f),
        [Downpour] = (Storm, 3.4f),
        [FogHorizontal] = (Fog, .7f),
        [FogDiagonal] = (Fog, .7f),
        [Ash] = (new()
        {
            Clouds = 1, Darkness = .6f, Horizon = (.64f, .62f, .61f), HorizonShare = 1, Veil = .45f, Fade = 6, FadeEnd = 30, Mist = .15f, Overcast = .88f,
            Light = (.88f, .86f, .85f), Falls = Falling.Ash, FallAmount = .62f, FallSlant = .29f,
        }, .8f),
        [Sandstorm] = (new()
        {
            Clouds = 1, Darkness = .2f, Horizon = (.86f, .73f, .50f), HorizonShare = 1, Veil = 1, Fade = 1, FadeEnd = 17, Mist = .55f, Overcast = .8f,
            Light = (1, .93f, .78f), Falls = Falling.Sand, FallAmount = .9f, FallSlant = 8.3f,
        }, 3),
        [Shade] = (new()
        {
            Clouds = .96f, Darkness = .35f, Horizon = (.74f, .77f, .81f), HorizonShare = .9f, Fade = 11, FadeEnd = 40, Mist = .10f, Overcast = .88f, Light = (.87f, .88f, .91f),
        }, 1.6f),
        [Drought] = (new() { Clouds = 0, Horizon = (.99f, .93f, .76f), HorizonShare = .75f, Fade = 12, FadeEnd = 42, Sun = 1, Light = (1.13f, 1.08f, .97f) }, .4f),
    };

    /// <summary>A weather's sky and how fast its clouds drift, where 1 is a fair day's speed. Null for one that isn't here: under water, falling leaves or a hack's own.</summary>
    public static (Heavens Sky, float Speed)? Of(int weather) => Known.TryGetValue(weather, out var look) ? look : null;

    /// <summary>
    /// A sky for a weather that nobody described, from how the game lights it: a darker picture has grey clouds, and a brighter one a hot sun.
    /// </summary>
    public static Heavens From((float R, float G, float B) light)
    {
        float bright = (light.R + light.G + light.B) / 3;
        return bright switch
        {
            < .98f => Known[Shade].Sky with { Darkness = Math.Clamp((1 - bright) * 2.5f, .1f, 1), Light = light },
            > 1.02f => Known[Drought].Sky with { Light = light },
            _ => Fair,
        };
    }
}
