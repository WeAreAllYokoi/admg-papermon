// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>What falls in the low view.</summary>
internal enum Falling
{
    Nothing, Rain, Snow, Ash, Sand,
}

/// <summary>The sky over the low view and the weather under it. The defaults are a fair day's, which leave the picture as it is without weather.</summary>
internal sealed record Heavens
{
    /// <summary>How much of the sky clouds cover, from 0 to 1. Above a half they close up and hide the blue.</summary>
    public float Clouds { get; init; } = .5f;

    /// <summary>How dark closed clouds are, from 0 to 1.</summary>
    public float Darkness { get; init; }

    /// <summary>How far the clouds and the mist have drifted, in seconds of a fair day, or null for the scenery's own clock.</summary>
    public float? Drifted { get; init; }

    /// <summary>The colour near the ground by day, which the far land fades into, and how much of it there is.</summary>
    public (float R, float G, float B) Horizon { get; init; } = (.8f, .9f, .97f);

    public float HorizonShare { get; init; }

    /// <summary>How much that colour hides the clouds too, as in fog.</summary>
    public float Veil { get; init; }

    /// <summary>How many cells behind the player the land starts to fade, and where it's gone.</summary>
    public float Fade { get; init; } = 14;

    public float FadeEnd { get; init; } = 14 * 3.2f;

    /// <summary>How thick the mist on the ground is, from 0 to 1.</summary>
    public float Mist { get; init; }

    /// <summary>How much of the sun the clouds hold back. All of it leaves soft light with hardly a shadow.</summary>
    public float Overcast { get; init; }

    /// <summary>Whether the sun itself is seen, from 0 to 1.</summary>
    public float Sun { get; init; }

    /// <summary>What the land's colours are multiplied by.</summary>
    public (float R, float G, float B) Light { get; init; } = (1, 1, 1);

    public Falling Falls { get; init; }

    /// <summary>How much of it falls, from 0 to 1, and how far it's blown to the left for each cell it falls.</summary>
    public float FallAmount { get; init; }

    public float FallSlant { get; init; }

    /// <summary>A colour for what falls, or null for its own.</summary>
    public (float R, float G, float B)? FallColour { get; init; }

    /// <summary>How bright lightning is, from 0 to 1.</summary>
    public float Flash { get; init; }

    /// <summary>Where a bolt is, from the left edge at 0 to the right at 1, or null for none.</summary>
    public float? Bolt { get; init; }
}
