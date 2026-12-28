// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
// Ported from camera.lua and focus.lua.

namespace PapermonField;

/// <summary>From low behind the player, and Papermon's three views: 3D narrows with distance, the other two don't, and HGSS looks a little further up the map.</summary>
internal enum FieldView { Behind, Perspective, Original, Hgss }

/// <summary>Papermon's field camera: how far it leans, how many pixels a cell takes, and how strongly it narrows with distance.</summary>
internal readonly record struct FieldCamera(float Depth, float Rise, float Scale, float Inverse, float OriginY, float Lift)
{
    public static readonly float Tilt = MathF.PI / 180 * (90 - 48.68f);
    public static readonly float FloorDepth = MathF.Cos(Tilt), WallRise = MathF.Sin(Tilt);
    private static readonly float InverseFocal = 2 * MathF.Tan(MathF.PI / 180 * (16.18f / 2));

    /// <summary>The view's centre and size in cells, for a game view of <paramref name="vw"/> by <paramref name="vh"/> pixels.</summary>
    public static (float X, float Z, float Width, float Height) Frame(FieldMeta map, float camX, float camY, float vw, float vh, float aspect, bool indoors, FieldView view)
    {
        float x = (camX + vw * .5f) / 16, z = (camY + vh * .5f) / 16 + .23f;
        float height = MathF.Max(vh, vw / aspect) / 16;
        if (view == FieldView.Perspective && indoors && map.Width <= 19 && map.Height <= 13 && map.Width <= height * aspect)
        {
            height = MathF.Max(height, (map.Width + .5f) / aspect + (map.Height - 1) * .5f * WallRise * InverseFocal);
        }

        return (x, z, height * aspect, height);
    }

    /// <summary>The low view's camera. See <see cref="LowView"/>.</summary>
    public static FieldCamera Low(float zoom, float scale, float height, float lift)
    {
        float angle = LowView.Angle(zoom);
        return new(MathF.Sin(angle), MathF.Cos(angle), scale, LowView.InverseFocal / height, LowView.At, lift);
    }

    public static FieldCamera For(FieldMeta map, float scale, float height, float lift, FieldView view) =>
        new(map.ViewDepth, WallRise, scale, view == FieldView.Perspective ? InverseFocal / height : 0, view == FieldView.Hgss ? .554f : .5f, lift);

    public (float X, float Y, float Depth, float Unit) Project(float dx, float y, float dz)
    {
        y -= Lift;
        float depth = dz * Rise + y * Depth, unit = Scale / MathF.Max(.25f, 1 - depth * Inverse);
        return (dx * unit, (dz * Depth - y * Rise) * unit, depth, unit);
    }

    private float? GroundZ(float y)
    {
        float q = y / Scale, slope = Depth + q * Rise * Inverse;
        return slope <= .05f ? null : q / slope;
    }

    /// <summary>How many cells the sun's map covers, so both edges of the view stay inside it.</summary>
    public (float Extent, float Across) SunExtent(float width, float height)
    {
        float pixels = height * Scale;
        float north = GroundZ(-pixels * OriginY) ?? 0, south = GroundZ(pixels * (1 - OriginY)) ?? 0;
        float across = MathF.Max(28, width * 1.6f);
        return (MathF.Max(across, MathF.Ceiling((MathF.Max(-north, south) + .5f) / .49f)), across);
    }
}
