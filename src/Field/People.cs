// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using Godot;

namespace PapermonField;

/// <summary>The characters of a frame on the graphics card: their sheet, what stands, what lies on the floor, and the things with a shape of their own.</summary>
internal sealed class People(Gpu gpu)
{
    private readonly Target _sheet = gpu.Picture(Poses.SheetWidth, Poses.SheetHeight, Screens.Rgba);
    private readonly Dictionary<FieldObject, GpuMesh> _shapes = [];
    private readonly List<(Rid Vertices, Rid Indices, Rid Row)> _things = [];
    private GpuMesh? _body, _marks, _attached;
    private Rid _outline, _seen;
    private bool _anySeen;

    /// <summary>Takes the characters of the next frame.</summary>
    public void Load(Poses poses)
    {
        gpu.Free(_outline);
        gpu.Free(_seen);
        gpu.Free(_body);
        gpu.Free(_marks);
        gpu.Free(_attached);
        (_body, _marks, _attached, _outline, _seen) = (null, null, null, default, default);
        _anySeen = poses.SeenIndices > 0;
        foreach (var (vertices, _, row) in _things)
        {
            gpu.Free(vertices, row);
        }

        _things.Clear();
        foreach (var (thing, place) in poses.Things)
        {
            if (!_shapes.TryGetValue(thing, out var shape))
            {
                _shapes[thing] = shape = gpu.Mesh(thing.File.Bytes("VERT"), thing.File.Bytes("INDX"));
            }

            var row = gpu.Own(gpu.Device.VertexBufferCreate(Gpu.InstanceBytes, System.Runtime.InteropServices.MemoryMarshal.AsBytes(place.AsSpan()).ToArray()));
            _things.Add((gpu.Array(shape.Vertices, (uint)(thing.File.Bytes("VERT").Length / Gpu.VertexBytes), row), shape.IndexArray, row));
        }

        gpu.Device.TextureUpdate(_sheet.Texture, 0, poses.Sheet);
        if (poses.BodyIndices.Length > 0)
        {
            _body = gpu.Mesh(poses.Body, poses.BodyIndices);
            if (_anySeen)
            {
                _seen = gpu.Own(gpu.Device.IndexArrayCreate(_body.Indices, 0, (uint)poses.SeenIndices));
            }

            if (poses.Outline is var (first, count))
            {
                _outline = gpu.Own(gpu.Device.IndexArrayCreate(_body.Indices, (uint)first, (uint)count));
            }
        }

        if (poses.MarkIndices.Length > 0)
        {
            _marks = gpu.Mesh(poses.Marks, poses.MarkIndices);
        }

        if (poses.AttachedIndices.Length > 0)
        {
            _attached = gpu.Mesh(poses.Attached, poses.AttachedIndices);
        }
    }

    /// <summary>Draws them into the picture, what lies on the floor and on the healing machine first.</summary>
    public void Draw(Pass pass, int channels)
    {
        var ink = new Ink(Blend.Alpha, DepthUse.Write, channels);
        foreach (var mesh in new[] { _attached, _marks }.OfType<GpuMesh>())
        {
            pass.Draw(mesh, new Paint(_sheet, false), ink);
        }

        Draw(pass, ink, true);
    }

    /// <summary>Draws what stands: the things with a shape, and with <paramref name="flat"/> the upright pictures too.</summary>
    public void Draw(Pass pass, Ink ink, bool flat)
    {
        if (_body is not null && _anySeen && flat)
        {
            pass.Draw(_body, new Paint(_sheet, false), ink, _seen);
        }

        Things(pass, ink);
    }

    /// <summary>Draws them for the water's mirror, with those that a bridge covers.</summary>
    public void DrawMirrored(Pass pass, Ink ink)
    {
        if (_body is not null)
        {
            pass.Draw(_body, new Paint(_sheet, false), ink);
        }

        Things(pass, ink);
    }

    /// <summary>Draws the player and what they ride, and with <paramref name="over"/> also on top of whatever stands in front of them.</summary>
    public void DrawPlayer(Pass pass, bool over)
    {
        if (_body is not null && _outline.IsValid)
        {
            pass.Draw(_body, new Paint(_sheet, false), new Ink(Blend.Replace, over ? DepthUse.None : DepthUse.TestEqual), _outline);
        }
    }

    /// <summary>Marks the visible part of every character and thing in the picture's alpha.</summary>
    public void DrawSeen(Pass pass) => Draw(pass, new Ink(Blend.Replace, DepthUse.TestEqual, 8), true);

    private void Things(Pass pass, Ink ink)
    {
        foreach (var (vertices, indices, _) in _things)
        {
            pass.DrawMany(vertices, indices, 1, new Paint(_sheet, false, 1), ink);
        }
    }
}
