// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// What a picture is: a character, what the player surfs on, a mark over someone's head, a moving door, a footprint, a ripple, the
/// ring around someone in a hot spring, a puff of dust or water, or the arrow at an exit.
/// </summary>
internal enum PoseKind { Character, Mount, Emote, Door, Track, Ripple, Ring, Puff, Gate, Arrow }

/// <summary>The healing machine at work: its balls, what one looks like, its screen, and how bright that is.</summary>
internal sealed record Healing(int Balls, byte[]? Ball, PosePicture? Screen, float Level);

/// <summary>A picture and the part of it that's used, in pixels.</summary>
internal sealed record PosePicture(int Width, int Height, byte[] Pixels, (int X, int Y, int Width, int Height) Part);

/// <summary>A character as the game draws it now: its picture and where it stands, in map pixels.</summary>
internal sealed record Pose(int Width, int Height, byte[] Pixels, float X, float Y)
{
    /// <summary>How far the game moves the picture from where the character stands, as in a jump (up is negative).</summary>
    public float OffsetX { get; init; }

    public float OffsetY { get; init; }

    public PoseKind Kind { get; init; }

    public bool Player { get; init; }

    public bool Mounted { get; init; }

    public bool Reflects { get; init; } = true;

    public bool Swims { get; init; }

    /// <summary>Whether it's on the lower of two levels: below a bridge, where there is one.</summary>
    public bool Under { get; init; }

    /// <summary>How much closer to the viewer it stands, in cells, for a picture in front of another on the same spot. Below 0 for the one behind.</summary>
    public float Nearer { get; init; }

    public float Alpha { get; init; } = 1;

    /// <summary>The solid shape drawn in place of the picture, for a thing that has one.</summary>
    public FieldObject? Solid { get; init; }

    /// <summary>Whether it's a lifeless thing with no shape of its own, which stands as a plain picture.</summary>
    public bool Lifeless { get; init; }
}
