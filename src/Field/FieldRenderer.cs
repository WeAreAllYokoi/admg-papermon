// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
// Ported from renderer.lua, water.lua and focus.lua: the passes, their order and their numbers are Papermon's.

using Godot;
using RD = Godot.RenderingDevice;

namespace PapermonField;

/// <summary>One frame of the game's field, in map pixels.</summary>
internal sealed record FieldFrame(float CameraX, float CameraY, int ViewWidth, int ViewHeight, int Width, int Height, double Time, IReadOnlyList<Pose> Poses)
{
    /// <summary>The player's place, for the focus of the lens and what stands in front of them. Null when they're hidden.</summary>
    public (float X, float Y)? Player { get; init; }

    /// <summary>The evening's light, from 0 by day to 1 at sunset.</summary>
    public float Dusk { get; init; }

    /// <summary>How much of each colour the time of day takes away.</summary>
    public (float R, float G, float B) Shade { get; init; }

    /// <summary>How far a dark cave can be seen, in game pixels from the middle; below 0 there's no limit.</summary>
    public float FlashRadius { get; init; } = -1;

    /// <summary>Whether the lit circle is round the player, as the game draws it, and not in the middle of the screen, as Papermon does.</summary>
    public bool FlashAtPlayer { get; init; }

    /// <summary>Which of Papermon's views it's seen in.</summary>
    public FieldView View { get; init; }

    /// <summary>The healing machine, while it works.</summary>
    public Healing? Healing { get; init; }

    /// <summary>How many extra pixels each block of the scenery takes when poison hurts the party, 0 for none.</summary>
    public int Mosaic { get; init; }
}

/// <summary>Draws a map the way Papermon does. Render thread only.</summary>
internal sealed class FieldRenderer : IDisposable
{
    private const RD.DataFormat Rgba = RD.DataFormat.R8G8B8A8Unorm;
    private const int SunSize = 768, MaskSize = 256;
    private static readonly Color Dark = new(.047f, .06f, .098f);
    private readonly Pass _scene, _cutout, _light, _mirror, _coverage, _air, _lens, _mosaic;
    private readonly Pass[] _blur;
    private readonly Target _sun, _sunDepth, _contact, _scratch, _soft;
    private Target? _view, _depth, _volume, _ping, _pong, _final, _reflected, _reflectedDepth, _crop, _cropDepth, _people;
    private GpuMesh? _body, _marks, _attached;
    private Rid _outline;
    private readonly Dictionary<FieldObject, GpuMesh> _shapes = [];
    private readonly List<(Rid Vertices, Rid Indices, Rid Row)> _things = [];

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
        Fit(64, 64);
        var (scene, sun, mirror) = (Gpu.Frame(_view!, _depth).Format, Gpu.Frame(_sun, _sunDepth).Format, Gpu.Frame(_reflected!, _reflectedDepth).Format);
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
        foreach (var (pass, target) in new[] { (_coverage, _contact), (_blur[0], _contact), (_blur[0], _view!), (_air, _volume!), (_lens, _final!), (_mosaic, _view!) })
        {
            Gpu.Pipeline(pass.Shader.Rid, Blend.Replace, DepthUse.None, 15, Gpu.Frame(target, null).Format, false);
        }
    }

    /// <summary>Whether the pictures are already this size, so that drawing keeps the last one it returned.</summary>
    public bool Fits(int width, int height) => _view is { } view && view.Width == width && view.Height == height;

    private void Fit(int width, int height)
    {
        if (_view is { } old && old.Width == width && old.Height == height)
        {
            return;
        }

        foreach (var picture in new[] { _view, _depth, _volume, _ping, _pong, _final, _reflected, _reflectedDepth })
        {
            Gpu.Free(picture);
        }

        int w = (width + 3) / 4, h = (height + 3) / 4;
        _view = Gpu.Picture(width, height, Rgba);
        _depth = Gpu.Picture(width, height, RD.DataFormat.D32Sfloat);
        _final = Gpu.Picture(width, height, Rgba);
        _ping = Gpu.Picture(w, h, Rgba);
        _pong = Gpu.Picture(w, h, Rgba);
        _volume = Gpu.Picture(w, h, RD.DataFormat.R16G16B16A16Sfloat);
        _reflected = Gpu.Picture(w, h, Rgba);
        _reflectedDepth = Gpu.Picture(w, h, RD.DataFormat.D32Sfloat);
    }

    private void LoadPoses(Poses poses)
    {
        Gpu.Free(_outline);
        Gpu.Free(_body);
        Gpu.Free(_marks);
        Gpu.Free(_attached);
        (_body, _marks, _attached, _outline) = (null, null, null, default);
        foreach (var (vertices, _, row) in _things)
        {
            Gpu.Free(vertices, row);
        }

        _things.Clear();
        foreach (var (thing, place) in poses.Things)
        {
            if (!_shapes.TryGetValue(thing, out var shape))
            {
                _shapes[thing] = shape = Gpu.Mesh(thing.File.Bytes("VERT"), thing.File.Bytes("INDX"));
            }

            var row = Gpu.Own(Gpu.Device.VertexBufferCreate(Gpu.InstanceBytes, System.Runtime.InteropServices.MemoryMarshal.AsBytes(place.AsSpan()).ToArray()));
            _things.Add((Gpu.Array(shape.Vertices, (uint)(thing.File.Bytes("VERT").Length / Gpu.VertexBytes), row), shape.IndexArray, row));
        }

        _people ??= Gpu.Picture(Poses.SheetWidth, Poses.SheetHeight, Rgba);
        Gpu.Device.TextureUpdate(_people.Texture, 0, poses.Sheet);
        if (poses.BodyIndices.Length > 0)
        {
            _body = Gpu.Mesh(poses.Body, poses.BodyIndices);
            if (poses.Outline is var (first, count))
            {
                _outline = Gpu.Own(Gpu.Device.IndexArrayCreate(_body.Indices, (uint)first, (uint)count));
            }
        }

        if (poses.MarkIndices.Length > 0)
        {
            _marks = Gpu.Mesh(poses.Marks, poses.MarkIndices);
        }

        if (poses.AttachedIndices.Length > 0)
        {
            _attached = Gpu.Mesh(poses.Attached, poses.AttachedIndices);
        }
    }

    // What every pass over the scene is told: the camera, the sun and the clock
    private sealed record View(FieldMeta Map, FieldCamera Camera, (float X, float Z) Centre, (float X, float Z) Focus,
        (float X, float Z) Shadow, (float X, float Z) Slope, float Extent, float Moment, float Width, float Height,
        float South)
    {
        public bool Indoors => (Map.MapType == 8 && !Map.Outdoor) || Map.MapType == 9;

        public void Project(Pass pass, Target target, float scale)
        {
            pass.Set("sheetSize", Map.TextureWidth, Map.TextureHeight);
            pass.Set("centre", Centre.X, Centre.Z);
            pass.Set("shadowCentre", Shadow.X, Shadow.Z);
            pass.Set("walkAt", Focus.X, Focus.Z - .1f);
            pass.Set("moment", Moment);
            pass.Set("extent", Extent);
            pass.Set("worldOffset", Map.OriginX, Map.OriginZ);
            pass.Set("resolution", target.Width, target.Height);
            pass.Set("sunSlope", Slope.X, Slope.Z);
            pass.Set("camera", Camera.Depth, Camera.Rise, scale, Camera.Inverse);
            pass.Set("eyeLevel", Camera.Lift);
            pass.Set("originY", Camera.OriginY);
            pass.Set("datum", Map.Datum);
        }
    }

    private static View Look(FieldMap map, FieldFrame frame)
    {
        var meta = map.Field.Meta;
        bool indoors = (meta.MapType == 8 && !meta.Outdoor) || meta.MapType == 9;
        var (x, z, width, height) = FieldCamera.Frame(meta, frame.CameraX, frame.CameraY, frame.ViewWidth, frame.ViewHeight, (float)frame.Width / frame.Height, indoors, frame.View);
        var player = frame.Player ?? (frame.CameraX + frame.ViewWidth / 2f - 8, frame.CameraY + frame.ViewHeight / 2f - 8);
        (float X, float Z) focus = (player.X / 16 + .5f, player.Y / 16 + .78f);
        float lift = meta.Climb ? map.Field.Surface(focus.X - .5f, focus.Z - .78f) : 0;
        float south = meta.SetBack ? lift : 0;
        (z, focus.Z) = (z + south, focus.Z + south);
        var camera = FieldCamera.For(meta, frame.Height / height, height, lift, frame.View);
        (float X, float Z) slope = meta.Cave ? (-1.14f, -.69f) : indoors ? (-.52f, .34f) : (-.84f, .48f);
        float extent = camera.SunExtent(width, height).Extent, texel = extent / MaskSize;

        // The shadow's grid stays put in the world as the camera moves over it
        float Snap(float at, int origin) => MathF.Floor((at + origin) / texel + .5f) * texel - origin;
        return new View(meta, camera, (x, z), focus, (Snap(x, meta.OriginX), Snap(z, meta.OriginZ)), slope, extent,
            (float)(frame.Time % 7200), width, height, south);
    }

    /// <summary>Draws the frame and returns the picture, <see cref="FieldFrame.Width"/> by <see cref="FieldFrame.Height"/>.</summary>
    public Target Draw(FieldMap map, FieldFrame frame)
    {
        Fit(frame.Width, frame.Height);
        var poses = new Poses(map.Field, frame.Poses, frame.Healing);
        LoadPoses(poses);
        var view = Look(map, frame);
        Sun(map, view);
        var reflected = Mirror(map, view, frame.Height);
        var (crop, at) = Framing(map.Field, frame.Player is not null, view);
        foreach (var pass in new[] { _scene, _cutout })
        {
            view.Project(pass, _view!, view.Camera.Scale);
            Light(pass, map, view, frame, reflected);
            pass.Set("displayLight", poses.ScreenLight);
            pass.Set("trayLight", poses.TrayLight);
        }

        _scene.Set("removeForeground", 0);
        _scene.Set("cropOrigin", 0, 0);
        if (frame.Mosaic > 0)
        {
            // Only the scenery is pixelated; whoever stands in it isn't
            _scene.Begin(_final!, _depth, Dark);
            Scenery(_scene, map, 15);
            _scene.End();
            Pixelate(frame);
            _scene.Begin(_view!, _depth, null, false);
        }
        else
        {
            _scene.Begin(_view!, _depth, Dark);
            Scenery(_scene, map, 15);
        }

        People(_scene, map, 15);
        _scene.End();
        if (crop is not null)
        {
            _cutout.Set("removeForeground", 1);
            _cutout.Set("cropOrigin", at.Left, at.Top);
            _cutout.Begin(crop, _cropDepth, Dark with { A = 0 });
            Scenery(_cutout, map, 7);
            People(_cutout, map, 7);

            // The picture's alpha keeps the player's visible outline
            if (_body is not null && _outline.IsValid)
            {
                _cutout.Draw(_body, _people!, false, Blend.Replace, DepthUse.TestEqual, 8, _outline);
            }

            _cutout.End();
        }

        Air(view);
        float lens = MathF.Min(1, (view.Indoors ? 9.6f : 9.35f) / view.Height), step = .00355f * lens;
        Blur(_blur[4], _view!, _ping!, step * frame.Height / frame.Width, 0);
        Blur(_blur[5], _ping!, _pong!, 0, step);
        Lens(view, frame, at, crop, lens);
        return _final!;
    }

    // The sun's own view: how high the first thing it meets is, then how much of the ground that covers
    private void Sun(FieldMap map, View view)
    {
        view.Project(_light, _sun, view.Camera.Scale);
        _light.Begin(_sun, _sunDepth, new Color(0, 0, 0));
        Scenery(_light, map, 15);
        if (_body is not null && view.Map.Outdoor && !view.Map.Cave)
        {
            _light.Draw(_body, _people!, false, Blend.Lighten, DepthUse.None);
        }

        Things(_light, Blend.Lighten, DepthUse.None);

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
        pass.Draw(map.Mesh, map.Texture, true, Blend.Replace, DepthUse.Write, channels, map.Solid);
        foreach (var (vertices, indices, count) in map.Instances)
        {
            pass.DrawMany(vertices, indices, count, map.Texture, true, 16, Blend.Replace, DepthUse.Write, channels);
        }
    }

    private void Things(Pass pass, Blend blend, DepthUse depth, int channels = 15)
    {
        foreach (var (vertices, indices, _) in _things)
        {
            pass.DrawMany(vertices, indices, 1, _people!, false, 1, blend, depth, channels);
        }
    }

    // The world upside down in the water, at a quarter of the size, when any water is near enough to see
    private Target? Mirror(FieldMap map, View view, int height)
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

        view.Project(_mirror, _reflected!, view.Camera.Scale * _reflected!.Height / height);
        _mirror.Begin(_reflected, _reflectedDepth, new Color(0, 0, 0, 0));
        Scenery(_mirror, map, 15);
        if (_body is not null)
        {
            _mirror.Draw(_body, _people!, false, Blend.Replace, DepthUse.Write);
        }

        Things(_mirror, Blend.Replace, DepthUse.Write);

        _mirror.End();
        return _reflected;
    }

    private void Light(Pass pass, FieldMap map, View view, FieldFrame frame, Target? reflected)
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

    private void Pixelate(FieldFrame frame)
    {
        int block = frame.Mosaic + 1;
        _mosaic.Set("gameSize", frame.ViewWidth, frame.ViewHeight);
        _mosaic.Set("origin", Rest(frame.ViewWidth - 240, block), Rest(frame.ViewHeight - 160, block));
        _mosaic.Set("blockSize", block);
        _mosaic.Begin(_view!, null, null);
        _mosaic.Fill(_final!);
        _mosaic.End();

        static float Rest(int spare, int block) => ((int)MathF.Floor(spare / 2f) % block + block) % block;
    }

    private void People(Pass pass, FieldMap map, int channels)
    {
        if (_attached is not null)
        {
            pass.Draw(_attached, _people!, false, Blend.Alpha, DepthUse.Write, channels);
        }

        if (_marks is not null)
        {
            pass.Draw(_marks, _people!, false, Blend.Alpha, DepthUse.Write, channels);
        }

        if (_body is not null)
        {
            pass.Draw(_body, _people!, false, Blend.Alpha, DepthUse.Write, channels);
        }

        Things(pass, Blend.Alpha, DepthUse.Write, channels);

        if (map.Glass is { } glass)
        {
            pass.Draw(map.Mesh, map.Texture, true, Blend.Alpha, DepthUse.Test, channels, glass);
        }
    }

    // Where the player is on screen, in pixels, and five points on them as screen place and depth
    private readonly record struct Subject(float X, float Y, float Unit, float Depth, float[] Near, float[] Mid, float[] High, float[] Crown,
        int Left, int Top, int Radius, bool Overhead);

    // With something in front of the player, a second small picture is drawn without it
    private (Target? Crop, Subject At) Framing(Field field, bool visible, View view)
    {
        var (camera, focus) = (view.Camera, view.Focus);
        int w = _view!.Width, h = _view.Height;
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

    private void Air(View view)
    {
        var camera = view.Camera;
        _air.Set("geometry", _depth!, false);
        _air.Set("outdoors", view.Map.Outdoor ? 1 : 0);
        _air.Set("camera", camera.Depth, camera.Rise, camera.Scale, camera.Inverse);
        _air.Set("eyeLevel", camera.Lift);
        _air.Set("originY", camera.OriginY);
        _air.Set("datum", view.Map.Datum);
        _air.Set("centre", view.Centre.X, view.Centre.Z);
        _air.Set("viewSize", _view!.Width, _view.Height);
        _air.Set("origin", view.Map.OriginX, view.Map.OriginZ);
        _air.Set("sunMap", _sun);
        _air.Set("shadowCentre", view.Shadow.X, view.Shadow.Z);
        _air.Set("extent", view.Extent);
        _air.Set("sunSlope", view.Slope.X, view.Slope.Z);
        _air.Set("moment", view.Moment);
        _air.Begin(_volume!, null, new Color(0, 0, 0));
        _air.Fill(_view);
        _air.End();
    }

    private void Lens(View view, FieldFrame frame, Subject at, Target? crop, float scale)
    {
        _lens.Set("haze", _pong!);
        _lens.Set("revealed", crop ?? _view!, crop is null);
        _lens.Set("geometry", _depth!, false);
        _lens.Set("atmosphere", _volume!);
        _lens.Set("volumeSize", _volume!.Width, _volume.Height);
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
        _lens.Set("flashCentre", frame.FlashAtPlayer ? at.X / _view!.Width : .5f, frame.FlashAtPlayer ? at.Y / _view!.Height : .5f);
        _lens.Set("strength", 1);
        _lens.Set("lensScale", scale);
        _lens.Set("outdoors", view.Map.Outdoor ? 1 : 0);
        TimeOfDay(_lens, view.Map, frame);
        _lens.Set("pixel", 1f / _view!.Width, 1f / _view.Height);
        _lens.Set("gameSize", frame.ViewWidth, frame.ViewHeight);
        _lens.Begin(_final!, null, null);
        _lens.Fill(_view);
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
