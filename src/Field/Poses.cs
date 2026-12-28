// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
// Ported from actors.lua and mesh.lua.

using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>The characters of one frame: one sheet with their pictures, upright quads, and the shadows at their feet.</summary>
internal sealed class Poses
{
    public const int SheetWidth = 512, SheetHeight = 512;

    /// <summary>The widest and highest picture that the sheet has room for, with its edge.</summary>
    public const int WidestPicture = SheetWidth - 2;
    private const float Sx = 1 / 16f, Su = 1f / SheetWidth, Sv = 1f / SheetHeight;

    // How many pixels above their feet a character's head ends, with a little room
    private const float OverHead = 23;

    // How tall a pixel of a picture stands, so that the camera's lean leaves it square
    private readonly float _sy;

    // How steeply the low view looks down, or 0 in Papermon's own views
    private readonly float _slope;
    private readonly List<float> _body = [], _marks = [], _attached = [];
    private readonly List<uint> _bodyIndices = [], _markIndices = [], _attachedIndices = [];
    private readonly List<(FieldObject Thing, float[] Row)> _things = [];
    private readonly Field _field;
    private int _x = 1, _y = 1, _row;

    public Poses(Field field, IEnumerable<Pose> poses, Healing? healing = null, float rise = 0)
    {
        (_field, _sy) = (field, Sx / (rise > 0 ? rise : FieldCamera.WallRise));
        _slope = rise > 0 ? MathF.Sqrt(1 - rise * rise) / rise : 0;
        if (healing is not null)
        {
            Heal(healing);
        }

        // After the others come the marks over heads, those at a bridge last. Behind them are those that a bridge covers in the game, where only
        // their reflection can be seen
        int? marks = null, high = null, covered = null;
        foreach (var (pose, hidden) in poses.Select(p => (p, Covered(p))).OrderBy(p => p.Item2).ThenBy(p => p.p.Kind == PoseKind.Emote).ThenBy(p => IsOnTop(p.p)))
        {
            int first = _bodyIndices.Count;
            if (hidden)
            {
                covered ??= first;
            }
            else if (pose.Kind == PoseKind.Emote)
            {
                marks ??= first;
                high ??= IsOnTop(pose) ? first : null;
            }

            Add(pose);
            if (pose.Player && _bodyIndices.Count > first)
            {
                // What the player rides is packed just before them and belongs to the same outline
                first = pose.Mounted ? 0 : first;
                Outline = (first, _bodyIndices.Count - first);
            }
        }

        SeenIndices = covered ?? _bodyIndices.Count;
        (Emotes, OnTop) = (Until(marks), Until(high));

        (int, int)? Until(int? from) => from is { } start && start < SeenIndices ? (start, SeenIndices - start) : null;
    }

    // A bridge would hide a mark over someone who stands under one or behind it. The game draws it in front of everything.
    private bool IsOnTop(Pose pose) => pose.Kind == PoseKind.Emote && _field.IsBehindBridge(pose.X / 16, pose.Y / 16);

    private bool Covered(Pose pose) =>
        pose is { Under: true, Player: false, Kind: PoseKind.Character, Solid: null } && _field.Covers(pose.X / 16, pose.Y / 16);

    public byte[] Sheet { get; } = new byte[SheetWidth * SheetHeight * 4];

    /// <summary>How many of <see cref="BodyIndices"/> belong to characters that are seen. The rest only show in water.</summary>
    public int SeenIndices { get; }

    /// <summary>The player's part of <see cref="BodyIndices"/>.</summary>
    public (int First, int Count)? Outline { get; }

    /// <summary>The part of <see cref="BodyIndices"/> with the marks over heads.</summary>
    public (int First, int Count)? Emotes { get; }

    /// <summary>The part of <see cref="Emotes"/> that nothing in the field hides.</summary>
    public (int First, int Count)? OnTop { get; }

    /// <summary>The part of <see cref="MarkIndices"/> with the arrow at an exit, when nothing in the field hides it.</summary>
    public (int First, int Count)? Arrow { get; private set; }

    /// <summary>The solid shapes, each with its place: centre and brightness, size, and where its picture is on the sheet.</summary>
    public IReadOnlyList<(FieldObject Thing, float[] Row)> Things => _things;

    public ReadOnlySpan<byte> Body => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_body));

    public ReadOnlySpan<byte> BodyIndices => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_bodyIndices));

    public ReadOnlySpan<byte> Marks => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_marks));

    public ReadOnlySpan<byte> MarkIndices => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_markIndices));

    /// <summary>The healing machine's balls and screen, on the machine.</summary>
    public ReadOnlySpan<byte> Attached => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_attached));

    public ReadOnlySpan<byte> AttachedIndices => MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_attachedIndices));

    /// <summary>The light of the machine's screen and of its balls: a place, and how strong it is.</summary>
    public float[] ScreenLight { get; private set; } = [0, 0, 0, 0];

    public float[] TrayLight { get; private set; } = [0, 0, 0, 0];

    // Each ball sits in its own hole of the tray, and the screen's lit part on the machine's
    private void Heal(Healing healing)
    {
        if (!_field.Meta.Anchors.TryGetValue("tray", out float[][]? tray) || !_field.Meta.Anchors.TryGetValue("monitor", out float[][]? monitor))
        {
            return;
        }

        if (healing.Ball is { } ball && Pack(new Pose(8, 8, ball, 0, 0)) is var (u, v))
        {
            float[] l = tray[0], r = tray[1], b = tray[3];
            for (int i = 0; i < Math.Min(6, healing.Balls); i++)
            {
                // The game's places for the balls, 6 pixels apart across and 4 down
                int left = i % 2 * 6, top = i / 2 * 4;
                float[] Point(float x, float y)
                {
                    float s = (left + 4 + (x - 4) * .68f) / 14, t = (top + 4 + (y - 4) * .574f) / 16;
                    return [l[0] + (r[0] - l[0]) * s, l[1] + (b[1] - l[1]) * t + .009f, l[2] + (b[2] - l[2]) * t];
                }

                for (int y = 0; y < 8; y++)
                {
                    for (int x = 0; x < 8; x++)
                    {
                        if (ball[(y * 8 + x) * 4 + 3] != 0)
                        {
                            Attach([Point(x, y), Point(x + 1, y), Point(x + 1, y + 1), Point(x, y + 1)], new Spot(u + x, v + y, 1, 1));
                        }
                    }
                }
            }
        }

        if (healing.Screen is { } screen && Pack(new Pose(screen.Width, screen.Height, screen.Pixels, 0, 0)) is var (p, q))
        {
            var part = screen.Part;
            Attach(monitor, new Spot(p + part.X, q + part.Y, part.Width, part.Height));
        }

        float[] Centre(float[][] a, float strength) => [(a[0][0] + a[2][0]) / 2, (a[0][1] + a[2][1]) / 2, (a[0][2] + a[2][2]) / 2, strength];
        ScreenLight = Centre(monitor, healing.Level);
        TrayLight = Centre(tray, healing.Balls > 0 ? .3f + .7f * healing.Level : 0);
    }

    // A part of the characters' sheet, in pixels
    private readonly record struct Spot(float U, float V, float W, float H);

    // A picture on four corners of the machine, from its top left one round
    private void Attach(float[][] corners, Spot spot)
    {
        var ((u, v, w, h), a, b, c, d) = (spot, corners[0], corners[1], corners[2], corners[3]);
        var (e, f) = (new[] { b[0] - a[0], b[1] - a[1], b[2] - a[2] }, new[] { d[0] - a[0], d[1] - a[1], d[2] - a[2] });
        float x = f[1] * e[2] - f[2] * e[1], y = f[2] * e[0] - f[0] * e[2], z = f[0] * e[1] - f[1] * e[0];
        float n = MathF.Max(1e-9f, MathF.Sqrt(x * x + y * y + z * z));
        uint first = (uint)(_attached.Count / 16);
        foreach (var (at, s, t) in new[] { (a, u, v), (b, u + w, v), (c, u + w, v + h), (d, u, v + h) })
        {
            _attached.AddRange([at[0], at[1], at[2], s * Su, t * Sv, x / n, y / n, z / n, 9, 1, 1, 1, u * Su, v * Sv, (u + w) * Su, (v + h) * Sv]);
        }

        _attachedIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
    }

    private (int U, int V)? Pack(Pose pose)
    {
        if (_x + pose.Width > SheetWidth - 1)
        {
            (_x, _y, _row) = (1, _y + _row + 2, 0);
        }

        if (_y + pose.Height > SheetHeight - 1)
        {
            return null;
        }

        for (int y = 0; y < pose.Height; y++)
        {
            pose.Pixels.AsSpan(y * pose.Width * 4, pose.Width * 4).CopyTo(Sheet.AsSpan(((_y + y) * SheetWidth + _x) * 4));
        }

        var at = (_x, _y);
        _x += pose.Width + 2;
        _row = Math.Max(_row, pose.Height);
        return at;
    }

    /// <summary>The empty rows under the picture's lowest visible pixel.</summary>
    public static int FootGap(Pose pose)
    {
        for (int gap = 0; gap < pose.Height; gap++)
        {
            int row = (pose.Height - 1 - gap) * pose.Width;
            for (int x = 0; x < pose.Width; x++)
            {
                if (pose.Pixels[(row + x) * 4 + 3] >= 128)
                {
                    return gap;
                }
            }
        }

        return 0;
    }

    private void Add(Pose pose)
    {
        float south = _field.South(pose.X / 16, pose.Y / 16);
        if (Pack(pose) is not var (u, v) || AddMark(pose, u, v, south))
        {
            return;
        }

        // Whoever isn't the player and is out on the water swims there
        if (pose.Kind == PoseKind.Character && !pose.Player
            && _field.Cell((int)MathF.Floor(pose.X / 16 + .5f), (int)MathF.Floor(pose.Y / 16 + .5f)).HasFlag(CellFlags.Surf))
        {
            pose = pose with { Swims = !pose.Lifeless };
        }

        float support = _field.ActorSurface(pose.X / 16, pose.Y / 16, pose.Under);
        float x = pose.X / 16 + .5f, z = pose.Y / 16 + .78f + south, ahead = _field.Ahead(pose.X / 16, pose.Y / 16);
        if (pose.Kind == PoseKind.Mount)
        {
            float bob = pose.OffsetY;
            float under = .19f + bob * _sy;
            Billboard(x, _field.Surface(pose.X / 16, pose.Y / 16, pose.Under) - under, z - .03f, u, v, pose, 4, ahead, under);
            return;
        }

        if (pose.Kind == PoseKind.Emote)
        {
            Billboard(x, support + 1.65f - pose.OffsetY * _sy, z + .05f, u, v, pose, 8, ahead);
            return;
        }

        float bottom = support + .02f - pose.OffsetY * _sy;
        if (pose.Lifeless)
        {
            var (height, down) = _field.ObjectSurface(pose.X / 16, pose.Y / 16, pose.Under);
            Billboard(x + pose.OffsetX * Sx, height + .02f - pose.OffsetY * _sy, z + down + pose.Nearer, u, v, pose, 4);
            return;
        }

        if (pose.Swims)
        {
            bottom -= .116f;
        }

        if (pose.Mounted)
        {
            bottom += .45f;
        }

        // A sitting character's hips stay over the seat, its feet in front of the cushion
        float seated = pose.Mounted || pose.Swims ? 0 : Seat(pose.X / 16, pose.Y / 16);
        if (seated > 0)
        {
            z += .16f * seated;
            bottom -= MathF.Min(support * .66f, 3.8f * _sy) * seated;
        }

        z += _field.FootOffset(pose.X / 16, pose.Y / 16);
        float centre = x + pose.OffsetX * Sx;
        int gap = FootGap(pose);
        int cx = (int)MathF.Floor(pose.X / 16 + .5f), cz = (int)MathF.Floor(pose.Y / 16 + .5f);
        if (!pose.Mounted && _field.Cell(cx, cz).HasFlag(CellFlags.Spring) && _field.Ledge(cx, cz, out float level, out _))
        {
            int cut = Math.Min(pose.Height - 1, Math.Max(0, (int)MathF.Ceiling((level - bottom) / _sy)));
            Upright((centre, bottom + cut * _sy, z - .21f), new Spot(u, v, pose.Width, pose.Height - cut), 26, Math.Max(0, gap - cut), level);
            return;
        }

        if (pose.Swims)
        {
            // Only the empty rows above the water keep the picture from its reflection
            gap = Math.Max(0, gap + (int)(MathF.Min(0, bottom) / _sy));
            Ring(_marks, _markIndices, centre, z - gap * Sx / FieldCamera.FloorDepth, 0);
        }

        Upright((centre, bottom, z), new Spot(u, v, pose.Width, pose.Height), pose.Reflects ? 4 : 26, gap, support, ahead);
        if (!_field.Meta.Outdoor && bottom >= -.02f && !pose.Swims && !pose.Mounted && pose.Alpha > .25f)
        {
            float foot = z - .42f * seated - gap * Sx / FieldCamera.FloorDepth;
            FootShadow(centre, foot, support, -pose.OffsetY, new Spot(u, v, pose.Width, pose.Height - gap));
        }
    }

    // Whatever isn't a character: doors, things with a shape, gates, and marks on the ground. False for a character.
    private bool AddMark(Pose pose, int u, int v, float south)
    {
        if (pose.Kind == PoseKind.Door)
        {
            Door((int)(pose.X / 16), (int)(pose.Y / 16), u, v, pose);
            return true;
        }

        if (pose.Solid is { } solid)
        {
            Thing(solid, pose, u, v);
            return true;
        }

        if (pose.Kind == PoseKind.Gate)
        {
            Gate(pose.X / 16, pose.Y / 16, u, v, pose);
            return true;
        }

        // It lies on the ground, as in Papermon. Rock at the exit can be higher and would hide it, so there it's at the
        // player's height and on top of everything. One that points north lies on the ground there, behind the player's
        // head. In the low view the head would hide all of it, so it stands upright at the north edge of their cell,
        // just over the head.
        if (pose.Kind == PoseKind.Arrow)
        {
            float column = (pose.X + pose.OffsetX) / 16, row = (pose.Y + pose.OffsetY) / 16;
            bool isNorth = pose.OffsetY < 0;
            int first = _markIndices.Count;
            float feet = _field.Surface(pose.X / 16, pose.Y / 16, pose.Under);
            if (isNorth && _slope > 0)
            {
                Stand(column, feet + OverHead * _sy - _slope * .78f, row + south + 1, u, v, pose);
            }
            else
            {
                Stamp(column, (isNorth ? _field.Surface(column, row) : feet) + .009f, row + south, u, v, pose);
            }

            Arrow = isNorth && _slope == 0 ? null : (first, _markIndices.Count - first);
            return true;
        }

        // These come with the cell they belong to
        if (pose.Kind is PoseKind.Track or PoseKind.Ripple)
        {
            bool track = pose.Kind == PoseKind.Track;
            Stamp(pose.X / 16, (track ? _field.Surface(pose.X / 16, pose.Y / 16, pose.Under) : 0) + .009f, pose.Y / 16 + (track ? south : .375f), u, v, pose);
            return true;
        }

        if (pose.Kind == PoseKind.Ring)
        {
            int i = (int)MathF.Floor(pose.X / 16 + .5f), j = (int)MathF.Floor(pose.Y / 16 + .5f);
            Ring(_body, _bodyIndices, pose.X / 16 + .5f, pose.Y / 16 + .57f, _field.Ledge(i, j, out float pool, out _) ? pool : 0);
            return true;
        }

        if (pose.Kind == PoseKind.Puff)
        {
            Billboard(pose.X / 16 + .5f, _field.ActorSurface(pose.X / 16, pose.Y / 16, pose.Under) + .02f, pose.Y / 16 + .83f + south, u, v, pose, 8,
                _field.Ahead(pose.X / 16, pose.Y / 16));
            return true;
        }

        return false;
    }

    private void Thing(FieldObject solid, Pose pose, int u, int v)
    {
        var (support, down) = _field.ObjectSurface(pose.X / 16, pose.Y / 16, pose.Under);
        float x = pose.X / 16 + .5f + pose.OffsetX / 16, z = pose.Y / 16 + down + .55f - (solid.Ship ? 1 : 0) + _field.South(pose.X / 16, pose.Y / 16);
        _things.Add((solid, [x, support + .014f - pose.OffsetY / 16, z, 1, 1, 1, FieldCamera.FloorDepth / _field.Meta.ViewDepth, u, v]));
        if (solid.Shadow > 0)
        {
            RoundShadow(x, z, solid.Shadow, support);
        }
    }

    // A gate that turns on its post, which the game draws from above: its picture in layers, for the bars, and the post under them
    private void Gate(float x, float z, int u, int v, Pose pose)
    {
        const float Bars = .36f, Top = .58f, Layer = .045f;
        const int Post = 3;
        float ground = MathF.Min(_field.Surface(x - 1, z - 1), _field.Surface(x, z));
        for (float y = .01f; y < Bars; y += Layer)
        {
            Slab(Post, Post, y);
        }

        for (float y = Bars; y <= Top; y += Layer)
        {
            Slab(pose.Width / 2, pose.Height / 2, y);
        }

        // The middle of the picture, this far each way
        void Slab(int across, int down, float y)
        {
            float w = across * Sx, d = down * Sx;
            y += ground;
            Attach([[x - w, y, z - d], [x + w, y, z - d], [x + w, y, z + d], [x - w, y, z + d]], new Spot(u + pose.Width / 2 - across, v + pose.Height / 2 - down, across * 2, down * 2));
        }
    }

    // An upright picture among the marks, from its foot up
    private void Stand(float x, float y, float z, int u, int v, Pose pose)
    {
        uint first = (uint)(_marks.Count / 16);
        foreach (var (dx, dy) in new[] { (0, 0), (1, 0), (1, 1), (0, 1) })
        {
            _marks.AddRange([x + dx, y + (1 - dy) * pose.Height * _sy, z,
                (u + dx * pose.Width) * Su, (v + dy * pose.Height) * Sv, 0, 0, 1, 8, x + .5f, 1, 1,
                u * Su, v * Sv, (u + pose.Width) * Su, (v + pose.Height) * Sv]);
        }

        _markIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
    }

    // A picture lying on the ground
    private void Stamp(float x, float y, float z, int u, int v, Pose pose)
    {
        uint first = (uint)(_marks.Count / 16);
        foreach (var (dx, dz) in new[] { (0, 0), (1, 0), (1, 1), (0, 1) })
        {
            _marks.AddRange([x + dx, y, z + dz, (u + dx * pose.Width) * Su, (v + dz * pose.Height) * Sv, 0, 1, 0, 8, 1, 1, 1,
                u * Su, v * Sv, (u + pose.Width) * Su, (v + pose.Height) * Sv]);
        }

        _markIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
    }

    // A small ring of ripples around someone in the water
    private static void Ring(List<float> into, List<uint> indices, float x, float z, float level)
    {
        const float Inner = .322f, Outer = .498f, Ratio = .56f;
        const int Segments = 12;
        float y = level + .027f;
        for (int i = 0; i < Segments; i++)
        {
            uint first = (uint)(into.Count / 16);
            foreach (var (at, r) in new[] { (i, Inner), (i + 1, Inner), (i + 1, Outer), (i, Outer) })
            {
                float a = 2 * MathF.PI * (at % Segments) / Segments;
                into.AddRange([x + r * MathF.Sin(a), y, z + r * Ratio * MathF.Cos(a), 0, 0, 0, 1, 0, 18, 1, 1, 1, 0, 0, Su, Sv]);
            }

            indices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
        }
    }

    // A soft round shadow where a thing touches the ground, over the edge of a ledge if there is one
    private void RoundShadow(float x, float z, float width, float support)
    {
        float a = width * .5425f, b = width * .2945f, y = support + .013f;
        for (int j = (int)MathF.Floor(z - b); j <= (int)MathF.Floor(z + b); j++)
        {
            for (int i = (int)MathF.Floor(x - a); i <= (int)MathF.Floor(x + a); i++)
            {
                if (_field.Ledge(i, j, out float plate, out var surface) && MathF.Abs(plate - support) < .05f)
                {
                    for (int k = 0; k + 2 < surface.Length; k += 3)
                    {
                        Mark(surface[k], surface[k + 1] + .013f, surface[k + 2]);
                        _markIndices.Add((uint)(_marks.Count / 16 - 1));
                    }
                }
            }
        }

        uint first = (uint)(_marks.Count / 16);
        Mark(x - a, y, z - b);
        Mark(x + a, y, z - b);
        Mark(x + a, y, z + b);
        Mark(x - a, y, z + b);
        _markIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);

        void Mark(float px, float py, float pz) => _marks.AddRange([px, py, pz, (px - x) / a, (pz - z) / b, 0, 1, 0, 7, 1, 1, 1, 0, 0, 0, 0]);
    }

    // A plain upright picture, without the live poses' own depth and rim light. If it's drawn further forward, the part of it that's under
    // water stays there.
    private void Billboard(float x, float y, float z, int u, int v, Pose pose, float kind, float ahead = 0, float under = 0)
    {
        float high = pose.Height * _sy, wet = ahead > 0 ? Math.Clamp(under / high, 0, 1) : 0;
        if (wet > 0)
        {
            Flat((x, y, z), high, (u, v), pose, kind, (0, wet));
        }

        if (wet < 1)
        {
            Flat((x, y, z), high, (u, v), pose, kind, (wet, 1), ahead);
        }
    }

    // The doorway's own geometry says where the door is
    private void Door(int x, int z, int u, int v, Pose pose)
    {
        if (_field.Door(x, z) is var (foot, tall, front))
        {
            Flat((x + .5f, foot, z + front), tall * pose.Height / 16, (u, v), pose, 15);
        }
    }

    private void Flat((float X, float Y, float Z) at, float height, (int U, int V) spot, Pose pose, float kind) =>
        Flat(at, height, spot, pose, kind, (0, 1));

    // The part of a picture between two heights, each from 0 at its foot to 1 at its top. Its middle is in place of its red, for LowView.
    // Kind 15 has a colour.
    private void Flat((float X, float Y, float Z) at, float height, (int U, int V) spot, Pose pose, float kind, (float From, float To) part, float ahead = 0)
    {
        var ((x, y, z), (u, v)) = (at, spot);
        float l = x - pose.Width * Sx / 2, r = x + pose.Width * Sx / 2, top = y + height * part.To;
        float u0 = u * Su, v0 = v * Sv, u1 = (u + pose.Width) * Su, v1 = (v + pose.Height) * Sv;
        float high = v0 * part.To + v1 * (1 - part.To), low = v0 * part.From + v1 * (1 - part.From);
        y += height * part.From;
        uint first = (uint)(_body.Count / 16);
        foreach (var (px, py, s, t) in new[] { (l, top, u0, high), (r, top, u1, high), (r, y, u1, low), (l, y, u0, low) })
        {
            _body.AddRange([px, py, z, s, t, 0, Forward(ahead), 1, kind, kind == 15 ? 1 : x, 1, 1, u0, v0, u1, v1]);
        }

        _bodyIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
    }

    // How light.glsl is told that a picture is drawn further forward: see FieldRenderer
    private static float Forward(float ahead) => ahead > 0 ? 2 + ahead : 0;

    private float Seat(float x, float z)
    {
        int i = (int)MathF.Floor(x + .5f), j = (int)MathF.Floor(z + .5f);
        if (!_field.Cell(i, j).HasFlag(CellFlags.Seat))
        {
            return 0;
        }

        float t = Math.Clamp((.5f - MathF.Max(MathF.Abs(x - i), MathF.Abs(z - j))) / .39f, 0, 1);
        return t * t * (3 - 2 * t);
    }

    private void Upright((float X, float Y, float Z) at, Spot spot, float kind, float gap, float support, float ahead = 0)
    {
        var ((x, y, z), (u, v, w, h)) = (at, spot);
        float l = x - w * Sx / 2, r = x + w * Sx / 2, top = y + h * _sy;
        uint first = (uint)(_body.Count / 16);
        Corner(l, top, u, v);
        Corner(r, top, u + w, v);
        Corner(r, y, u + w, v + h);
        Corner(l, y, u, v + h);
        _bodyIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);

        // Upright pictures always face the camera, so their normal carries the ground's height instead, and their red
        // the middle, for LowView
        void Corner(float px, float py, float s, float t) =>
            _body.AddRange([px, py, z, s * Su, t * Sv, _field.MirrorsAnywhere ? support : MathF.Max(0, support), Forward(ahead), 1, kind, x, 1, 1, -Su, Sv, y, gap * _sy]);
    }

    // Indoors a character's own outline lies on the floor behind it, over the edge of a ledge if there is one
    private void FootShadow(float x, float z, float support, float lift, Spot spot)
    {
        var (u, v, w, h) = spot;
        float contact = 1 - MathF.Max(0, lift) / 6;
        if (contact <= 0)
        {
            return;
        }

        const float Lean = .12f / 16, Run = .45f / 16;
        float b = h * Run * .5f, a = w / 32 + h * Lean * .5f;
        x += h * Lean * .5f;
        z -= b;
        for (int j = (int)MathF.Floor(z - b); j <= (int)MathF.Floor(z + b); j++)
        {
            for (int i = (int)MathF.Floor(x - a); i <= (int)MathF.Floor(x + a); i++)
            {
                if (_field.Ledge(i, j, out float plate, out var surface) && surface.Length > 0 && MathF.Abs(plate - support) < .05f)
                {
                    for (int k = 0; k < surface.Length; k += 9)
                    {
                        uint n = (uint)(_marks.Count / 16);
                        Mark(surface[k], surface[k + 1] + .013f, surface[k + 2]);
                        Mark(surface[k + 3], surface[k + 4] + .013f, surface[k + 5]);
                        Mark(surface[k + 6], surface[k + 7] + .013f, surface[k + 8]);
                        _markIndices.AddRange([n, n + 1, n + 2]);
                    }
                }
            }
        }

        float y = support + .013f;
        uint first = (uint)(_marks.Count / 16);
        Mark(x - a, y, z - b);
        Mark(x + a, y, z - b);
        Mark(x + a, y, z + b);
        Mark(x - a, y, z + b);
        _markIndices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);

        void Mark(float px, float py, float pz)
        {
            float row = (pz - z + b) / Run, column = (px - x + (row - h * .5f) * Lean) * 16 + w * .5f;
            _marks.AddRange([px, py, pz, (u + column) * Su, (v + row) * Sv, 0, 1, 0, 30, contact, contact, contact, u * Su, v * Sv, (u + w) * Su, (v + h) * Sv]);
        }
    }
}
