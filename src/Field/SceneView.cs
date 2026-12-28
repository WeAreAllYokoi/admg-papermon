// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>What every pass over the scene is told: the camera, the sun and the clock.</summary>
internal sealed record SceneView(FieldMeta Map, FieldCamera Camera, (float X, float Z) Centre, (float X, float Z) Focus,
    (float X, float Z) Shadow, (float X, float Z) Slope, float Extent, float Moment, float Width, float Height,
    float South)
{
    // Any moment does for scenery that stands still, as long as it's always the same one
    private const float StillAt = 100;

    /// <summary>Whether petals fall, and autumn leaves.</summary>
    public bool Petals { get; init; }

    public bool Leaves { get; init; }

    /// <summary>Whether it's seen from low behind the player, with a sky.</summary>
    public bool Low { get; init; }

    /// <summary>How high the ground lies (<see cref="Hills"/>). Only the low view uses it.</summary>
    public required Target Ground { get; init; }

    public bool Indoors => (Map.MapType == 8 && !Map.Outdoor) || Map.MapType == 9;

    public void Project(Pass pass, Target target, float scale)
    {
        pass.Set("sheetSize", Map.TextureWidth, Map.TextureHeight);
        pass.Set("centre", Centre.X, Centre.Z);
        pass.Set("shadowCentre", Shadow.X, Shadow.Z);
        pass.Set("walkAt", Focus.X, Focus.Z - .1f);
        pass.Set("moment", Moment);
        pass.Set("petals", Petals ? 1 : 0);
        pass.Set("leaves", Leaves ? 1 : 0);
        pass.Set("violetSea", Map.Water is not null && Map.Map.StartsWith("JO_", StringComparison.Ordinal) ? 1 : 0);
        pass.Set("extent", Extent);
        pass.Set("worldOffset", Map.OriginX, Map.OriginZ);
        pass.Set("resolution", target.Width, target.Height);
        pass.Set("sunSlope", Slope.X, Slope.Z);
        pass.Set("camera", Camera.Depth, Camera.Rise, scale, Camera.Inverse);
        pass.Set("eyeLevel", Camera.Lift);
        pass.Set("originY", Camera.OriginY);
        pass.Set("datum", Map.Datum);
        pass.Set("lowView", Low ? 1 : 0);
        pass.Set("groundMap", Ground, false);
        pass.Set("groundFrom", Map.X0, Map.Z0);
    }

    /// <param name="mask">How many pixels wide the picture of the shadows is.</param>
    public static SceneView Of(FieldMap map, FieldFrame frame, int mask)
    {
        var meta = map.Field.Meta;
        bool low = LowView.Shows(meta, frame.View);
        // Rooms and caves are seen as Papermon shows them
        var eye = low || frame.View != FieldView.Behind ? frame.View : FieldView.Perspective;
        bool indoors = (meta.MapType == 8 && !meta.Outdoor) || meta.MapType == 9;
        var (x, z, width, height) = FieldCamera.Frame(meta, frame.CameraX, frame.CameraY, frame.ViewWidth, frame.ViewHeight, (float)frame.Width / frame.Height, indoors, eye);
        if (low)
        {
            height = LowView.Cells(frame.Zoom);
            width = height * frame.Width / frame.Height;
        }

        var player = frame.Player ?? (frame.CameraX + frame.ViewWidth / 2f - 8, frame.CameraY + frame.ViewHeight / 2f - 8);
        (float X, float Z) focus = (player.X / 16 + .5f, player.Y / 16 + .78f);
        float lift = low || meta.Climb ? map.Field.Surface(focus.X - .5f, focus.Z - .78f, frame.PlayerUnder) : 0;
        float south = map.Field.South(focus.X - .5f, focus.Z - .78f);
        (z, focus.Z) = (z + south, focus.Z + south);
        var camera = low ? FieldCamera.Low(frame.Zoom, frame.Height / height, height, lift) : FieldCamera.For(meta, frame.Height / height, height, lift, eye);
        (float X, float Z) slope = meta.Cave ? (-1.14f, -.69f) : indoors ? (-.52f, .34f) : (-.84f, .48f);
        float north = low ? LowView.ShadowNorth : 0, extent = low ? LowView.ShadowExtent : camera.SunExtent(width, height).Extent, texel = extent / mask;

        // The shadow's grid stays put in the world as the camera moves over it
        float Snap(float at, int origin) => MathF.Floor((at + origin) / texel + .5f) * texel - origin;
        return new SceneView(meta, camera, (x, z), focus, (Snap(x, meta.OriginX), Snap(z - north, meta.OriginZ)), slope, extent,
            frame.Still ? StillAt : (float)(frame.Time % 7200), width, height, south)
        {
            Petals = frame.Petals && !frame.Still,
            Leaves = frame.Leaves && !frame.Still,
            Low = low,
            Ground = map.Ground ?? map.Contact,
        };
    }
}
