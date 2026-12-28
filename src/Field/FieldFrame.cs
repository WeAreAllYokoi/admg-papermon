// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>One frame of the game's field, in map pixels.</summary>
internal sealed record FieldFrame(float CameraX, float CameraY, int ViewWidth, int ViewHeight, int Width, int Height, double Time, IReadOnlyList<Pose> Poses)
{
    /// <summary>The player's place, for the focus of the lens and what stands in front of them. Null when they're hidden.</summary>
    public (float X, float Y)? Player { get; init; }

    /// <summary>Whether the player is on the lower of two levels, as below a bridge.</summary>
    public bool PlayerUnder { get; init; }

    /// <summary>The evening's light, from 0 by day to 1 at sunset.</summary>
    public float Dusk { get; init; }

    /// <summary>How much of each colour the time of day takes away.</summary>
    public (float R, float G, float B) Shade { get; init; }

    /// <summary>How far a dark cave can be seen, in game pixels from the middle; below 0 there's no limit.</summary>
    public float FlashRadius { get; init; } = -1;

    /// <summary>Whether the lit circle is round the player, as the game draws it, and not in the middle of the screen, as Papermon does.</summary>
    public bool FlashAtPlayer { get; init; }

    /// <summary>Which view it's seen in.</summary>
    public FieldView View { get; init; }

    /// <summary>How far the low view is zoomed out, from 0 to 1.</summary>
    public float Zoom { get; init; } = LowView.StartZoom;

    /// <summary>The low view's clouds, the colour of its horizon and where the land starts to fade. A fair day's by default.</summary>
    public Heavens Heavens { get; init; } = new();

    /// <summary>Whether the scenery stands still, for players who get motion sickness.</summary>
    public bool Still { get; init; }

    /// <summary>Whether petals fall from trees in blossom when the breeze passes, and leaves from autumn trees.</summary>
    public bool Petals { get; init; }

    public bool Leaves { get; init; }

    /// <summary>Whether to note where the characters are seen, for a fog that goes behind them.</summary>
    public bool FindPeople { get; init; }

    /// <summary>The healing machine, while it works.</summary>
    public Healing? Healing { get; init; }

    /// <summary>How many extra pixels each block of the scenery takes when poison hurts the party, 0 for none.</summary>
    public int Mosaic { get; init; }
}
