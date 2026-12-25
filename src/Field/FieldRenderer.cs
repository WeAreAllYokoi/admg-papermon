// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
// Ported from renderer.lua, water.lua and focus.lua: the passes, their order and their numbers are Papermon's.

using Godot;
using RD = Godot.RenderingDevice;

namespace PapermonField;

/// <summary>Draws a map the way Papermon does. Render thread only.</summary>
internal sealed class FieldRenderer : IDisposable
{
    private const RD.DataFormat Rgba = Screens.Rgba;
    private const int SunSize = 768, MaskSize = 256;
    private static readonly Color Dark = new(.047f, .06f, .098f);
    private readonly Pass _scene, _cutout, _light, _mirror, _coverage, _air, _lens, _mosaic;
    private readonly Pass[] _blur;
    private readonly Target _sun, _sunDepth, _contact, _scratch, _soft;
    private Target? _crop, _cropDepth;
    private Screens? _screens;
    private readonly People _people;

    public FieldRenderer(RD device, Func<string, string> source)
    {
        Gpu = new Gpu(device);
        string light = source("light.glsl");
        var scene = Make("light", light, true);
        (_scene, _cutout) = (new Pass(Gpu, scene), new Pass(Gpu, scene));
        _light = new Pass(Gpu, Make("sun", light, true, "SUN_PASS"));
        _mirror = new Pass(Gpu, Make("mirror", light, true, "MIRROR_PASS"));
        _coverage = new Pass(Gpu, Make("coverage", source("coverage.glsl"), false));
        _air = new Pass(Gpu, Make("air", source("air.glsl"), false));
        _lens = new Pass(Gpu, Make("lens", Movable(source("lens.glsl")), false, "RESOLVE_EDGES"));
        _mosaic = new Pass(Gpu, Make("mosaic", source("mosaic.glsl"), false));
        var blur = Make("blur", source("blur.glsl"), false);
        _blur = [.. Enumerable.Range(0, 6).Select(_ => new Pass(Gpu, blur))];
        _sun = Gpu.Picture(SunSize, SunSize, RD.DataFormat.R16Sfloat);
        _sunDepth = Gpu.Picture(SunSize, SunSize, RD.DataFormat.D32Sfloat);
        _contact = Gpu.Picture(MaskSize, MaskSize, RD.DataFormat.R8G8Unorm);
        _scratch = Gpu.Picture(MaskSize, MaskSize, RD.DataFormat.R8G8Unorm);
        _soft = Gpu.Picture(MaskSize, MaskSize, RD.DataFormat.R8G8Unorm);
        _people = new People(Gpu);

        // Papermon's own circle has its middle at the screen's
        static string Movable(string lens)
        {
            const string Radius = "extern float flashRadius;", Range = "length((uv-.5)*gameSize)";
            return lens.Contains(Radius, StringComparison.Ordinal) && lens.Contains(Range, StringComparison.Ordinal)
                ? lens.Replace(Radius, Radius + "\nextern vec2 flashCentre;", StringComparison.Ordinal)
                    .Replace(Range, "length((uv-flashCentre)*gameSize)", StringComparison.Ordinal)
                : throw new InvalidDataException("Papermon's lens.glsl has changed: the circle of light isn't where it was.");
        }

        Shader Make(string name, string text, bool isScene, params string[] defines)
        {
            var shader = new Shader(device, name, text, isScene, defines);
            Gpu.Own(shader.Rid);
            return shader;
        }
    }

    public Gpu Gpu { get; }

    /// <summary>
    /// Has the graphics card's driver make ready every way the field is drawn, which can take it most of a second, so that the first
    /// map doesn't wait for it.
    /// </summary>
    public void Warm()
    {
        var on = Fit(64, 64);
        var (scene, sun, mirror) = (Gpu.Frame(on.View, on.Depth).Format, Gpu.Frame(_sun, _sunDepth).Format, Gpu.Frame(on.Reflected, on.ReflectedDepth).Format);
        foreach (int channels in new[] { 15, 7 })
        {
            Gpu.Pipeline(_scene.Shader.Rid, Blend.Replace, DepthUse.Write, channels, scene, true);
            Gpu.Pipeline(_scene.Shader.Rid, Blend.Alpha, DepthUse.Write, channels, scene, true);
            Gpu.Pipeline(_scene.Shader.Rid, Blend.Alpha, DepthUse.Test, channels, scene, true);
        }

        Gpu.Pipeline(_scene.Shader.Rid, Blend.Replace, DepthUse.TestEqual, 8, scene, true);
        Gpu.Pipeline(_light.Shader.Rid, Blend.Replace, DepthUse.Write, 15, sun, true);
        Gpu.Pipeline(_light.Shader.Rid, Blend.Lighten, DepthUse.None, 15, sun, true);
        Gpu.Pipeline(_mirror.Shader.Rid, Blend.Replace, DepthUse.Write, 15, mirror, true);
        foreach (var (pass, target) in new[] { (_coverage, _contact), (_blur[0], _contact), (_blur[0], on.View), (_air, on.Volume), (_lens, on.Final), (_mosaic, on.View) })
        {
            Gpu.Pipeline(pass.Shader.Rid, Blend.Replace, DepthUse.None, 15, Gpu.Frame(target, null).Format, false);
        }
    }

    /// <summary>Whether the pictures are already this size, so that drawing keeps the last one it returned.</summary>
    public bool Fits(int width, int height) => _screens is { } screens && screens.Width == width && screens.Height == height;

    private Screens Fit(int width, int height)
    {
        if (_screens is { } screens && Fits(width, height))
        {
            return screens;
        }

        _screens?.Free();
        return _screens = new Screens(Gpu, width, height);
    }

    /// <summary>Draws the frame and returns the picture, <see cref="FieldFrame.Width"/> by <see cref="FieldFrame.Height"/>.</summary>
    public Target Draw(FieldMap map, FieldFrame frame)
    {
        var on = Fit(frame.Width, frame.Height);
        var poses = new Poses(map.Field, frame.Poses, frame.Healing);
        _people.Load(poses);
        var view = SceneView.Of(map, frame, MaskSize);
        Sun(map, view);
        var reflected = Mirror(map, view, on);
        var (crop, at) = Framing(map.Field, frame.Player is not null, view, on);
        foreach (var pass in new[] { _scene, _cutout })
        {
            view.Project(pass, on.View, view.Camera.Scale);
            Light(pass, map, view, frame, reflected);
            pass.Set("displayLight", poses.ScreenLight);
            pass.Set("trayLight", poses.TrayLight);
        }

        _scene.Set("removeForeground", 0);
        _scene.Set("cropOrigin", 0, 0);
        if (frame.Mosaic > 0)
        {
            // Only the scenery is pixelated; whoever stands in it isn't
            _scene.Begin(on.Final, on.Depth, Dark);
            Scenery(_scene, map, 15);
            _scene.End();
            Pixelate(frame, on);
            _scene.Begin(on.View, on.Depth, null, false);
        }
        else
        {
            _scene.Begin(on.View, on.Depth, Dark);
            Scenery(_scene, map, 15);
        }

        _people.Draw(_scene, 15);
        Glass(_scene, map, 15);
        _scene.End();
        if (crop is not null)
        {
            _cutout.Set("removeForeground", 1);
            _cutout.Set("cropOrigin", at.Left, at.Top);
            _cutout.Begin(crop, _cropDepth, Dark with { A = 0 });
            Scenery(_cutout, map, 7);
            _people.Draw(_cutout, 7);
            Glass(_cutout, map, 7);

            // The picture's alpha keeps the player's visible outline
            _people.DrawOutline(_cutout);

            _cutout.End();
        }

        Air(view, on);
        float step = .00355f * LensScale(view);
        Blur(_blur[4], on.View, on.Ping, step * frame.Height / frame.Width, 0);
        Blur(_blur[5], on.Ping, on.Pong, 0, step);
        Lens(view, frame, at, crop, on);
        if (frame.FindPeople)
        {
            _scene.Begin(on.People, on.Depth, new Color(0, 0, 0, 0), false);
            _people.DrawSeen(_scene);
            _scene.End();
        }

        return on.Final;
    }

    /// <summary>Where the last frame's characters are seen, in its alpha, when it was asked for.</summary>
    public Target? Seen => _screens?.People;

    private static float LensScale(SceneView view) => MathF.Min(1, (view.Indoors ? 9.6f : 9.35f) / view.Height);

    // The sun's own view: how high the first thing it meets is, then how much of the ground that covers
    private void Sun(FieldMap map, SceneView view)
    {
        view.Project(_light, _sun, view.Camera.Scale);
        _light.Begin(_sun, _sunDepth, new Color(0, 0, 0));
        Scenery(_light, map, 15);
        _people.Draw(_light, new Ink(Blend.Lighten, DepthUse.None), view.Map.Outdoor && !view.Map.Cave);

        _light.End();
        bool office = view.Map.Office;
        _coverage.Set("texel", 1f / SunSize);
        _coverage.Set("sunSlope", view.Slope.X, view.Slope.Z);
        _coverage.Set("diffusion", office ? .48f : 0);
        _coverage.Set("datum", view.Map.Datum);
        _coverage.Begin(_contact, null, null);
        _coverage.Fill(_sun);
        _coverage.End();
        float step = (office ? .112f : .062f) / view.Extent, wide = .193f / view.Extent;
        Blur(_blur[0], _contact, _scratch, step, 0);
        Blur(_blur[1], _scratch, _soft, 0, step);
        if (office)
        {
            Blur(_blur[2], _soft, _scratch, wide, 0);
            Blur(_blur[3], _scratch, _soft, 0, wide);
        }
    }

    private static void Blur(Pass pass, Target from, Target to, float x, float y)
    {
        pass.Set("stepSize", x, y, 0);
        pass.Begin(to, null, null);
        pass.Fill(from);
        pass.End();
    }

    private static void Scenery(Pass pass, FieldMap map, int channels)
    {
        pass.Draw(map.Mesh, new Paint(map.Texture), new Ink(Blend.Replace, DepthUse.Write, channels), map.Solid);
        foreach (var (vertices, indices, count) in map.Instances)
        {
            pass.DrawMany(vertices, indices, count, new Paint(map.Texture, Tile: 16), new Ink(Blend.Replace, DepthUse.Write, channels));
        }
    }

    private static void Glass(Pass pass, FieldMap map, int channels)
    {
        if (map.Glass is { } glass)
        {
            pass.Draw(map.Mesh, new Paint(map.Texture), new Ink(Blend.Alpha, DepthUse.Test, channels), glass);
        }
    }

    // The world upside down in the water, at a quarter of the size, when any water is near enough to see
    private Target? Mirror(FieldMap map, SceneView view, Screens on)
    {
        if (map.Shore is null || view.Map.Water is not { } water)
        {
            return null;
        }

        var (x, z) = view.Centre;
        float dx = .775f * view.Width + 1, dz = 1.52f * view.Height + 1;
        float Of(string name) => water.GetProperty(name).GetSingle();
        if (Of("x") > x + dx || Of("X") + 1 < x - dx || Of("z") > z + dz || Of("Z") + 1 < z - dz)
        {
            return null;
        }

        view.Project(_mirror, on.Reflected, view.Camera.Scale * on.Reflected.Height / on.Height);
        _mirror.Begin(on.Reflected, on.ReflectedDepth, new Color(0, 0, 0, 0));
        Scenery(_mirror, map, 15);
        _people.Draw(_mirror, new Ink(Blend.Replace, DepthUse.Write), true);

        _mirror.End();
        return on.Reflected;
    }

    private void Light(Pass pass, FieldMap map, SceneView view, FieldFrame frame, Target? reflected)
    {
        var meta = view.Map;
        pass.Set("focus", view.Focus.X, view.Focus.Z);
        pass.Set("ao", map.Contact);
        pass.Set("backgroundFlash", 0);
        pass.Set("radiance", map.Glow ?? map.Contact);
        pass.Set("lampPower", map.Glow is not null && !meta.Outdoor ? 1 : 0);
        pass.Set("gridBounds", meta.X0, meta.Z0, meta.X1 - meta.X0 + 1, meta.Z1 - meta.Z0 + 1);
        TimeOfDay(pass, meta, frame);
        pass.Set("streetDepth", meta.StreetDepth);
        pass.Set("indoors", meta.Outdoor ? 0 : 1);
        pass.Set("cave", meta.Cave ? 1 : 0);
        pass.Set("reflections", reflected ?? map.Contact);
        pass.Set("shoreline", map.Shore ?? map.Contact);
        pass.Set("displayLight", 0, 0, 0, 0);
        pass.Set("trayLight", 0, 0, 0, 0);
        pass.Set("contactHeight", meta.ContactHeight);
        pass.Set("shadows", _sun);
        pass.Set("coverageTexel", 1f / MaskSize);
        pass.Set("contactMask", _contact);
        pass.Set("softMask", _soft);
    }

    private static void TimeOfDay(Pass pass, FieldMeta meta, FieldFrame frame)
    {
        var shade = meta.Outdoor ? frame.Shade : default;
        pass.Set("dusk", meta.Outdoor ? frame.Dusk : 0);
        pass.Set("timeShade", shade.R, shade.G, shade.B);
    }

    private void Pixelate(FieldFrame frame, Screens on)
    {
        int block = frame.Mosaic + 1;
        _mosaic.Set("gameSize", frame.ViewWidth, frame.ViewHeight);
        _mosaic.Set("origin", Rest(frame.ViewWidth - 240, block), Rest(frame.ViewHeight - 160, block));
        _mosaic.Set("blockSize", block);
        _mosaic.Begin(on.View, null, null);
        _mosaic.Fill(on.Final);
        _mosaic.End();

        static float Rest(int spare, int block) => ((int)MathF.Floor(spare / 2f) % block + block) % block;
    }

    // Where the player is on screen, in pixels, and five points on them as screen place and depth
    private readonly record struct Subject(float X, float Y, float Unit, float Depth, float[] Near, float[] Mid, float[] High, float[] Crown,
        int Left, int Top, int Radius, bool Overhead);

    // With something in front of the player, a second small picture is drawn without it
    private (Target? Crop, Subject At) Framing(Field field, bool visible, SceneView view, Screens screens)
    {
        var (camera, focus) = (view.Camera, view.Focus);
        int w = screens.Width, h = screens.Height;
        // The map's own place for the player, which is what its cells go by
        float on = focus.Z - view.South;
        float dx = focus.X - view.Centre.X, dz = focus.Z - view.Centre.Z, feet = field.ActorSurface(focus.X - .5f, on - .78f);
        float body = view.Map.Outdoor ? .72f : .83f;
        int cx = (int)MathF.Floor(focus.X), cz = (int)MathF.Floor(on - .28f);
        if (field.Cell(cx, cz).HasFlag(CellFlags.Spring) && field.Ledge(cx, cz, out float plate, out _))
        {
            (feet, dz, body) = (MathF.Max(feet, plate), dz - .21f, .44f);
        }

        var (px, py, depth, unit) = camera.Project(dx, feet + body, dz);
        float sx = w * .5f + px, sy = h * camera.OriginY + py;
        int r = (int)MathF.Ceiling(camera.Scale * 1.98f);
        bool seen = visible && sx + r > 0 && sx - r < w && sy + r > 0 && sy - r < h;
        // Where floors stand further south the higher they are, nothing covers a floor
        var (behind, overhead) = seen && !view.Map.SetBack ? field.Hides(focus.X, on) : (false, false);
        if (behind && _crop?.Width != 2 * r)
        {
            Gpu.Free(_crop);
            Gpu.Free(_cropDepth);
            _crop = Gpu.Picture(2 * r, 2 * r, Rgba);
            _cropDepth = Gpu.Picture(2 * r, 2 * r, RD.DataFormat.D32Sfloat);
        }

        float[] Probe(float at)
        {
            var (u, v, d, _) = camera.Project(dx, feet + at, dz);
            return [.5f + u / w, camera.OriginY + v / h, d];
        }

        var subject = new Subject(sx, sy, unit, depth, Probe(.185f), Probe(.58f), Probe(1.02f), Probe(body * 1.94f),
            (int)MathF.Floor(sx) - r, (int)MathF.Floor(sy) - r, r, overhead);
        return (behind ? _crop : null, subject);
    }

    private void Air(SceneView view, Screens on)
    {
        var camera = view.Camera;
        _air.Set("geometry", on.Depth, false);
        _air.Set("outdoors", view.Map.Outdoor ? 1 : 0);
        _air.Set("camera", camera.Depth, camera.Rise, camera.Scale, camera.Inverse);
        _air.Set("eyeLevel", camera.Lift);
        _air.Set("originY", camera.OriginY);
        _air.Set("datum", view.Map.Datum);
        _air.Set("centre", view.Centre.X, view.Centre.Z);
        _air.Set("viewSize", on.View.Width, on.View.Height);
        _air.Set("origin", view.Map.OriginX, view.Map.OriginZ);
        _air.Set("sunMap", _sun);
        _air.Set("shadowCentre", view.Shadow.X, view.Shadow.Z);
        _air.Set("extent", view.Extent);
        _air.Set("sunSlope", view.Slope.X, view.Slope.Z);
        _air.Set("moment", view.Moment);
        _air.Begin(on.Volume, null, new Color(0, 0, 0));
        _air.Fill(on.View);
        _air.End();
    }

    private void Lens(SceneView view, FieldFrame frame, Subject at, Target? crop, Screens on)
    {
        _lens.Set("haze", on.Pong);
        _lens.Set("revealed", crop ?? on.View, crop is null);
        _lens.Set("geometry", on.Depth, false);
        _lens.Set("atmosphere", on.Volume);
        _lens.Set("volumeSize", on.Volume.Width, on.Volume.Height);
        _lens.Set("mist", 1);
        _lens.Set("subject", at.X, at.Y, at.Unit, at.Depth);
        _lens.Set("probeFeet", at.Near);
        _lens.Set("probeMiddle", at.Mid);
        _lens.Set("probeHead", at.High);
        _lens.Set("probeCrown", at.Crown);
        _lens.Set("cutout", at.Left, at.Top, crop is null ? 0 : 2 * at.Radius, at.Overhead ? 1 : 0);
        _lens.Set("inverseDistance", view.Camera.Inverse);
        _lens.Set("hasDepth", 1);
        _lens.Set("flashRadius", frame.FlashRadius);
        _lens.Set("flashCentre", frame.FlashAtPlayer ? at.X / on.View.Width : .5f, frame.FlashAtPlayer ? at.Y / on.View.Height : .5f);
        _lens.Set("strength", 1);
        _lens.Set("lensScale", LensScale(view));
        _lens.Set("outdoors", view.Map.Outdoor ? 1 : 0);
        TimeOfDay(_lens, view.Map, frame);
        _lens.Set("pixel", 1f / on.View.Width, 1f / on.View.Height);
        _lens.Set("gameSize", frame.ViewWidth, frame.ViewHeight);
        _lens.Begin(on.Final, null, null);
        _lens.Fill(on.View);
        _lens.End();
    }

    public void Dispose()
    {
        foreach (var pass in _blur.Concat([_scene, _cutout, _light, _mirror, _coverage, _air, _lens, _mosaic]))
        {
            pass.Dispose();
        }

        Gpu.Dispose();
    }
}
