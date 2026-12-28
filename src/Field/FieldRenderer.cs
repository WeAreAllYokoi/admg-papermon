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

    // Full alpha where the scene has nothing at all
    private const string Outside = """
        extern highp Image geometry;
        extern float open;
        vec4 effect(vec4 tint, Image picture, vec2 uv, vec2 screen) {
            return vec4(0.,0.,0.,(1.-open)*step(.99999,Texel(geometry,uv).r));
        }
        """;
    private readonly Pass _scene, _cutout, _light, _mirror, _coverage, _air, _lens, _mosaic, _outside;
    private readonly Pass[] _blur;
    private readonly Target _sun, _sunDepth, _contact, _scratch, _soft;
    private Target? _crop, _cropDepth;
    private Screens? _screens;
    private readonly People _people;
    private WeakReference? _mirrored;
    private float _level, _strength = 1, _settled;

    public FieldRenderer(RD device, Func<string, string> source)
    {
        Gpu = new Gpu(device);
        string light = LowView.Scene(WeatherShader.Overcast(Forward(Sea.Into(Petals.Into(Breeze.Into(Lava.Into(RoomShade.Into(Level(Open(source("light.glsl")))))))))));
        var scene = Make("light", light, true);
        (_scene, _cutout) = (new Pass(Gpu, scene), new Pass(Gpu, scene));
        _light = new Pass(Gpu, Make("sun", light, true, "SUN_PASS"));
        _mirror = new Pass(Gpu, Make("mirror", light, true, "MIRROR_PASS"));
        _coverage = new Pass(Gpu, Make("coverage", source("coverage.glsl"), false));
        _air = new Pass(Gpu, Make("air", source("air.glsl"), false));
        _lens = new Pass(Gpu, Make("lens", LowView.Sky(Clear(Movable(source("lens.glsl")))), false, "RESOLVE_EDGES"));
        _mosaic = new Pass(Gpu, Make("mosaic", source("mosaic.glsl"), false));
        _outside = new Pass(Gpu, Make("outside", Outside, false));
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

        // Papermon opens a soft circle round a player whom something hides, and shows the ground there. What's in front of the player is left
        // out of it, but leaves and trunks beside them weren't, and lay over the player as lines and dark patches. Here what's beside them is
        // left out too, up to .62 of a cell north of their feet. Hoenn's water stays, as Papermon's own does: it's a little above the ground,
        // and there's nothing under it.
        static string Open(string light)
        {
            const string Front = "p.z>focus.y+.08", Beside = "p.z>focus.y-.62", Kept = "k!=3. && k!=5.";
            return light.Split(Front).Length == 3 && light.Split(Kept).Length == 2
                ? light.Replace(Front, Beside, StringComparison.Ordinal).Replace(Kept, "k!=2. && " + Kept, StringComparison.Ordinal)
                : throw new InvalidDataException("Papermon's light.glsl has changed: what it leaves out in front of the player isn't where it was.");
        }

        // Papermon's water mirrors as if it all lay at the ground's height. This mirrors at `mirrorLevel`, leaves out the scenery
        // under that, and fades with the distance from it, as Papermon's own does above the ground. At 0 it's Papermon's own.
        static string Level(string light)
        {
            (string Old, string New)[] changes =
            [
                ("extern vec4 modelPosition;", "extern vec4 modelPosition;\nextern float mirrorLevel;"),
                ("extern Image reflections;", "extern Image reflections;\nextern float mirrorLevel;\nextern float mirrorStrength;"),
                ("float mirrorOffset=livePose ? Surface.x : 0.;", "float mirrorOffset=livePose ? Surface.x+mirrorLevel : 2.*mirrorLevel;"),
                ("(d.y*camera.y-eyeLevel*camera.x)", "(d.y*camera.y-(eyeLevel-mirrorLevel)*camera.x)"),
                ("d.y*camera.x+eyeLevel*camera.y)", "d.y*camera.x+(eyeLevel-mirrorLevel)*camera.y)"),
                ("(1.-smoothstep(.4,.9,p.y));", "mirrorStrength*(1.-smoothstep(.4,.9,mirrorLevel==0. ? p.y : abs(p.y-mirrorLevel)));"),
                ("eye.y=-eye.y;", "eye.y=2.*mirrorLevel*camera.w-eye.y;"),
                ("    if (k==26.) discard;\n", "    if (k==26. || mirrorLevel!=0. && k!=4. && worldPos.y<mirrorLevel-.02) discard;\n"),
            ];
            return Lava.Change(light, changes);
        }

        // Someone can be drawn in front of rock that they stand behind. Only their depth changes for that: their place and size on the screen,
        // their shadow and their reflection stay as they are. How far they come forward is in the second number of their normal, plus 2, which
        // no normal has.
        static string Forward(string light) => Lava.Change(light, ("    // Clip-space depth must be linear before the perspective divide.\n", """
            #ifndef MIRROR_PASS
                if (Surface.y>1.5) {
                    float near=depth+Surface.y-2.;
                    clipDepth=-near*.018*k/max(.25,1.-near*camera.w);
                    surface.y=0.;
                }
            #endif
                // Clip-space depth must be linear before the perspective divide.

            """));

        // The player shows whole in that circle. Under a bridge both are fainter, as Papermon has it, or the player would seem to be on top.
        // Where the circle's picture is empty, still `Dark`, it isn't opened: nothing is built under some bridges.
        static string Clear(string lens)
        {
            const string First = "        float surround=mix(", Last = "smoothstep(.025,.73,cover));\n";
            const string Circle = """
                        float drawn=smoothstep(.004,.02,distance(layer.rgb,vec3(.047,.06,.098)));
                        float circle=.9*drawn*(1.-.52*cutout.w)*(1.-smoothstep(.75,1.5,radius));
                        c=mix(c,layer.rgb,max(circle,layer.a*mix(1.,.66,cutout.w))*smoothstep(.025,.73,cover));

                """;
            string text = lens.Replace("\r\n", "\n", StringComparison.Ordinal);
            int from = text.IndexOf(First, StringComparison.Ordinal), to = from < 0 ? -1 : text.IndexOf(Last, from, StringComparison.Ordinal);
            return to > 0
                ? text[..from] + Circle + text[(to + Last.Length)..]
                : throw new InvalidDataException("Papermon's lens.glsl has changed: what shows the player behind things isn't where it was.");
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
        Gpu.Pipeline(_scene.Shader.Rid, Blend.Replace, DepthUse.TestEqual, 15, scene, true);
        Gpu.Pipeline(_scene.Shader.Rid, Blend.Replace, DepthUse.None, 15, scene, true);
        Gpu.Pipeline(_scene.Shader.Rid, Blend.Replace, DepthUse.None, 8, scene, true);
        Gpu.Pipeline(_light.Shader.Rid, Blend.Replace, DepthUse.Write, 15, sun, true);
        Gpu.Pipeline(_light.Shader.Rid, Blend.Lighten, DepthUse.None, 15, sun, true);
        Gpu.Pipeline(_mirror.Shader.Rid, Blend.Replace, DepthUse.Write, 15, mirror, true);
        foreach (var (pass, target) in new[] { (_coverage, _contact), (_blur[0], _contact), (_blur[0], on.View), (_air, on.Volume), (_lens, on.Final), (_mosaic, on.View), (_outside, on.People) })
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
        map.Field.Upright = LowView.Shows(map.Field.Meta, frame.View) ? map.Falls : null;
        var view = SceneView.Of(map, frame, MaskSize);
        var poses = new Poses(map.Field, frame.Poses, frame.Healing, view.Low ? view.Camera.Rise : 0);
        _people.Load(poses);
        Sun(map, view);
        var reflected = Mirror(map, view, (float)(frame.Time % 7200), on);
        var (crop, at) = Framing(map.Field, frame, view, on);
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
            Scenery(_scene, map, view.Low, 15);
            _scene.End();
            Pixelate(frame, on);
            _scene.Begin(on.View, on.Depth, null, false);
        }
        else
        {
            _scene.Begin(on.View, on.Depth, Dark);
            Scenery(_scene, map, view.Low, 15);
        }

        _people.Draw(_scene, 15);
        Glass(_scene, map, 15);
        _people.DrawOnTop(_scene, 15);
        _scene.End();
        if (crop is not null)
        {
            _cutout.Set("removeForeground", 1);
            _cutout.Set("cropOrigin", at.Left, at.Top);
            _cutout.Begin(crop, _cropDepth, Dark with { A = 0 });
            Scenery(_cutout, map, view.Low, 7);
            _people.Draw(_cutout, 7);
            Glass(_cutout, map, 7);
            _people.DrawOnTop(_cutout, 15);

            // Last, with the player's outline in the picture's alpha. Whoever stands in front of the player stays in front, but a bridge's deck
            // is ground, which the circle doesn't leave out
            _people.DrawPlayer(_cutout, at.Overhead);
            _cutout.End();
        }

        Air(view, on);
        float step = .00355f * LensScale(view);
        Blur(_blur[4], on.View, on.Ping, step * frame.Height / frame.Width, 0);
        Blur(_blur[5], on.Ping, on.Pong, 0, step);
        Lens(map, view, frame, at, crop, on);
        if (frame.FindPeople)
        {
            // Where nothing is drawn, outside a room, there's nothing for the fog to lie on either. In the low view that's the sky, which it covers
            _outside.Set("geometry", on.Depth, false);
            _outside.Set("open", view.Low ? 1 : 0);
            _outside.Begin(on.People, null, null);
            _outside.Fill(on.View);
            _outside.End();
            _scene.Begin(on.People, on.Depth, null, false);
            _people.DrawSeen(_scene);
            _scene.End();
        }

        return on.Final;
    }

    /// <summary>Where the last frame's characters are seen, and where it shows nothing, in its alpha. Only when it was asked for.</summary>
    public Target? Seen => _screens?.People;

    private static float LensScale(SceneView view) => MathF.Min(1, (view.Indoors ? 9.6f : 9.35f) / view.Height);

    // The sun's own view: how high the first thing it meets is, then how much of the ground that covers
    private void Sun(FieldMap map, SceneView view)
    {
        view.Project(_light, _sun, view.Camera.Scale);
        _light.Begin(_sun, _sunDepth, new Color(0, 0, 0));
        Scenery(_light, map, view.Low, 15);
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

    private static void Scenery(Pass pass, FieldMap map, bool low, int channels)
    {
        var (paint, ink) = (new Paint(map.Texture), new Ink(Blend.Replace, DepthUse.Write, channels));
        if (low && map.Low is { } falls)
        {
            pass.Draw(map.Mesh, paint, ink, falls.Others);
            pass.Draw(falls.Upright, paint, ink);
        }
        else
        {
            pass.Draw(map.Mesh, paint, ink, map.Solid);
        }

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
    private Target? Mirror(FieldMap map, SceneView view, float now, Screens on)
    {
        if (map.Shore is null || view.Map.Water is not { } water)
        {
            return null;
        }

        var (x, z) = view.Centre;
        float dx = .775f * view.Width + 1, dz = 1.52f * view.Height + 1;
        if (view.Low)
        {
            // It sees further, and wider the further it sees
            (dx, dz) = (24, 30);
        }

        float Of(string name) => water.GetProperty(name).GetSingle();
        if (Of("x") > x + dx || Of("X") + 1 < x - dx || Of("z") > z + dz || Of("Z") + 1 < z - dz)
        {
            return null;
        }

        Settle(map, view, now);
        view.Project(_mirror, on.Reflected, view.Camera.Scale * on.Reflected.Height / on.Height);
        _mirror.Set("mirrorLevel", _level);
        _mirror.Begin(on.Reflected, on.ReflectedDepth, new Color(0, 0, 0, 0));
        Scenery(_mirror, map, view.Low, 15);
        _people.DrawMirrored(_mirror, new Ink(Blend.Replace, DepthUse.Write));

        _mirror.End();
        return on.Reflected;
    }

    // One height mirrors at a time, that of the water nearest the player. When that changes on a map, the reflections fade out and in again
    private void Settle(FieldMap map, SceneView view, float now)
    {
        const float Rate = 5, Nearer = .75f;
        float passed = Math.Clamp(now - _settled, 0, .1f);
        bool isNew = !ReferenceEquals(_mirrored?.Target, map);
        _settled = now;
        float nearest = float.MaxValue, same = float.MaxValue, level = 0;
        foreach (var (x, z, y) in map.Waters)
        {
            float away = MathF.Sqrt((x - view.Focus.X) * (x - view.Focus.X) + (z - view.Focus.Z) * (z - view.Focus.Z));
            if (away < nearest)
            {
                (nearest, level) = (away, y);
            }

            if (MathF.Abs(y - _level) < .3f)
            {
                same = MathF.Min(same, away);
            }
        }

        if (isNew)
        {
            (_mirrored, _level, _strength) = (new WeakReference(map), level, 1);
        }
        else if (MathF.Abs(level - _level) >= .3f && nearest + Nearer < same)
        {
            _strength -= passed * Rate;
            if (_strength <= 0)
            {
                (_level, _strength) = (level, 0);
            }
        }
        else
        {
            _strength = MathF.Min(1, _strength + passed * Rate);
        }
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
        pass.Set("mirrorLevel", _level);
        pass.Set("mirrorStrength", _strength);
        pass.Set("shoreline", (view.Low ? map.LowShore : null) ?? map.Shore ?? map.Contact);
        pass.Set("displayLight", 0, 0, 0, 0);
        pass.Set("trayLight", 0, 0, 0, 0);
        pass.Set("contactHeight", meta.ContactHeight);
        pass.Set("shadows", _sun);
        pass.Set("coverageTexel", 1f / MaskSize);
        pass.Set("contactMask", _contact);
        pass.Set("softMask", _soft);
        pass.Set("overcast", WeatherShader.Shaded(view, frame));
    }

    private static void TimeOfDay(Pass pass, FieldMeta meta, FieldFrame frame)
    {
        var shade = meta.Outdoor ? frame.Shade : (R: meta.Shade[0], G: meta.Shade[1], B: meta.Shade[2]);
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
        int Left, int Top, int Across, bool Overhead);

    // With something in front of the player, a second small picture is drawn without it
    private (Target? Crop, Subject At) Framing(Field field, FieldFrame frame, SceneView view, Screens screens)
    {
        var (camera, focus) = (view.Camera, view.Focus);
        int w = screens.Width, h = screens.Height;
        // The map's own place for the player, which is what its cells go by
        float on = focus.Z - view.South;
        float dx = focus.X - view.Centre.X, dz = focus.Z - view.Centre.Z, feet = field.ActorSurface(focus.X - .5f, on - .78f, frame.PlayerUnder);
        float body = view.Map.Outdoor ? .72f : .83f;
        int cx = (int)MathF.Floor(focus.X), cz = (int)MathF.Floor(on - .28f);
        if (field.Cell(cx, cz).HasFlag(CellFlags.Spring) && field.Ledge(cx, cz, out float plate, out _))
        {
            (feet, dz, body) = (MathF.Max(feet, plate), dz - .21f, .44f);
        }

        var (px, py, depth, unit) = camera.Project(dx, feet + body, dz);
        float sx = w * .5f + px, sy = h * camera.OriginY + py;
        int r = (int)MathF.Ceiling(camera.Scale * 1.98f);
        bool seen = frame.Player is not null && sx + r > 0 && sx - r < w && sy + r > 0 && sy - r < h;
        // Where floors stand further south the higher they are, nothing covers a floor
        var (behind, overhead) = !seen || view.Map.SetBack ? (false, false)
            : frame.PlayerUnder && field.IsBehindBridge(focus.X - .5f, on - .78f) ? (true, true) : view.Low ? (LowView.Hides(field, focus.X, on), field.Hides(focus.X, on).Overhead) : field.Hides(focus.X, on);
        // The low view looks through things all over the picture, not only near the player
        var (across, down) = view.Low ? (w, h) : (2 * r, 2 * r);
        if (behind && (_crop?.Width != across || _crop.Height != down))
        {
            Gpu.Free(_crop);
            Gpu.Free(_cropDepth);
            _crop = Gpu.Picture(across, down, Rgba);
            _cropDepth = Gpu.Picture(across, down, RD.DataFormat.D32Sfloat);
        }

        // Someone drawn further forward isn't hidden by themselves
        float ahead = field.Ahead(focus.X - .5f, on - .78f);
        float[] Probe(float at)
        {
            var (u, v, d, _) = camera.Project(dx, feet + at, dz);
            return [.5f + u / w, camera.OriginY + v / h, d + ahead];
        }

        // The lens is sharp up to 1.86 cells from where it's focused. It follows someone who's drawn further forward than that
        float focused = depth + MathF.Max(0, ahead - 1.86f);
        var subject = new Subject(sx, sy, unit, focused, Probe(.185f), Probe(.58f), Probe(1.02f), Probe(body * 1.94f),
            view.Low ? 0 : (int)MathF.Floor(sx) - r, view.Low ? 0 : (int)MathF.Floor(sy) - r, across, overhead);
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

    private void Lens(FieldMap map, SceneView view, FieldFrame frame, Subject at, Target? crop, Screens on)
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
        _lens.Set("cutout", at.Left, at.Top, crop is null ? 0 : at.Across, at.Overhead ? 1 : 0);
        _lens.Set("inverseDistance", view.Camera.Inverse);
        _lens.Set("hasDepth", 1);
        _lens.Set("flashRadius", frame.FlashRadius);
        _lens.Set("flashCentre", frame.FlashAtPlayer ? at.X / on.View.Width : .5f, frame.FlashAtPlayer ? at.Y / on.View.Height : .5f);
        _lens.Set("strength", 1);
        float night = LowView.Night(view.Map.Outdoor ? frame.Shade : default), horizon = 0;
        var (sooner, softer) = view.Low ? LowView.Lens(night) : (1, 1);
        if (view.Low)
        {
            var eye = view.Camera;
            horizon = eye.OriginY - eye.Depth / eye.Rise / eye.Inverse * eye.Scale / on.View.Height;
        }

        WeatherShader.Set(_lens, view, frame, horizon);
        var (rim, lens) = (map.Rim, view.Camera);
        _lens.Set("beyond", rim.R, rim.G, rim.B, lens.Lift);
        _lens.Set("lean", lens.Depth, lens.Rise, lens.Inverse, on.View.Height / lens.Scale);
        _lens.Set("aim", lens.OriginY);
        _lens.Set("night", night);
        _lens.Set("blurAmount", softer);
        _lens.Set("layerSize", crop?.Width ?? 1, crop?.Height ?? 1);
        _lens.Set("layerDepth", crop is null || _cropDepth is null ? on.Depth : _cropDepth, false);
        _lens.Set("opening", view.Low ? LowView.Opening : 1);
        _lens.Set("lensScale", LensScale(view) * sooner);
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
        foreach (var pass in _blur.Concat([_scene, _cutout, _light, _mirror, _coverage, _air, _lens, _mosaic, _outside]))
        {
            pass.Dispose();
        }

        Gpu.Dispose();
    }
}
