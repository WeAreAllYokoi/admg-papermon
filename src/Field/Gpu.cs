// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using Godot;
using RD = Godot.RenderingDevice;

namespace PapermonField;

internal enum Blend { Replace, Alpha, Lighten, Add }

internal enum DepthUse { None, Write, Test, TestEqual }

/// <summary>A picture on the graphics card, which passes draw into and read from.</summary>
internal sealed class Target(Rid texture, RD.DataFormat format, int width, int height)
{
    public Rid Texture { get; } = texture;
    public RD.DataFormat Format { get; } = format;
    public int Width { get; } = width;
    public int Height { get; } = height;
}

/// <summary>Triangles on the graphics card, in Papermon's own vertex layout.</summary>
internal sealed class GpuMesh
{
    public Rid Vertices, Indices, IndexArray, VertexArray;
    public int Triangles;
}

/// <summary>The small part of Godot's RenderingDevice the field needs, with everything made here freed together.</summary>
internal sealed class Gpu : IDisposable
{
    public const int VertexBytes = 64, InstanceBytes = 36;
    private readonly List<Rid> _owned = [];
    private readonly Dictionary<(Rid, Blend, DepthUse, int, long, bool), Rid> _pipelines = [];
    private readonly Dictionary<(Rid, Rid), (Rid Buffer, long Format)> _frames = [];
    private readonly long _sceneFormat;
    private readonly Rid _oneInstance;

    public Gpu(RD device)
    {
        Device = device;
        var attributes = new Godot.Collections.Array<RDVertexAttribute>();
        (int At, RD.DataFormat Format)[] vertex =
        [
            (0, RD.DataFormat.R32G32B32Sfloat), (12, RD.DataFormat.R32G32Sfloat), (20, RD.DataFormat.R32G32B32A32Sfloat),
            (36, RD.DataFormat.R32G32B32Sfloat), (48, RD.DataFormat.R32G32B32A32Sfloat),
        ];
        (int At, RD.DataFormat Format)[] instance =
        [
            (0, RD.DataFormat.R32G32B32A32Sfloat), (16, RD.DataFormat.R32G32B32Sfloat), (28, RD.DataFormat.R32G32Sfloat),
        ];
        uint location = 0;
        foreach (var (at, format) in vertex)
        {
            attributes.Add(new RDVertexAttribute { Location = location++, Offset = (uint)at, Format = format, Stride = VertexBytes });
        }

        foreach (var (at, format) in instance)
        {
            attributes.Add(new RDVertexAttribute { Location = location++, Offset = (uint)at, Format = format, Stride = InstanceBytes, Frequency = RD.VertexFrequency.Instance });
        }

        _sceneFormat = device.VertexFormatCreate(attributes);
        _oneInstance = Own(device.VertexBufferCreate(InstanceBytes, new byte[InstanceBytes]));
        Linear = Sampler(RD.SamplerFilter.Linear);
        Nearest = Sampler(RD.SamplerFilter.Nearest);
    }

    public RD Device { get; }

    public Rid Linear { get; }

    public Rid Nearest { get; }

    public Rid Own(Rid rid)
    {
        if (!rid.IsValid)
        {
            throw new InvalidOperationException("The graphics card refused something the 3D field needs.");
        }

        _owned.Add(rid);
        return rid;
    }

    public void Free(params ReadOnlySpan<Rid> rids)
    {
        foreach (var rid in rids)
        {
            if (rid.IsValid && _owned.Remove(rid))
            {
                Device.FreeRid(rid);
            }
        }
    }

    private Rid Sampler(RD.SamplerFilter filter) => Own(Device.SamplerCreate(new RDSamplerState
    {
        MinFilter = filter, MagFilter = filter,
        RepeatU = RD.SamplerRepeatMode.ClampToEdge, RepeatV = RD.SamplerRepeatMode.ClampToEdge,
    }));

    public Target Picture(int width, int height, RD.DataFormat format, byte[]? pixels = null)
    {
        bool depth = format == RD.DataFormat.D32Sfloat;
        var use = RD.TextureUsageBits.SamplingBit | RD.TextureUsageBits.CanCopyFromBit | RD.TextureUsageBits.CanUpdateBit;
        use |= depth ? RD.TextureUsageBits.DepthStencilAttachmentBit : RD.TextureUsageBits.ColorAttachmentBit;
        var data = new Godot.Collections.Array<byte[]>();
        if (pixels is not null)
        {
            data.Add(pixels);
        }

        var made = new RDTextureFormat { Width = (uint)width, Height = (uint)height, Format = format, UsageBits = use };
        return new Target(Own(Device.TextureCreate(made, new RDTextureView(), data)), format, width, height);
    }

    public void Free(Target? target)
    {
        if (target is null)
        {
            return;
        }

        // Godot frees a framebuffer with any of its pictures
        foreach (var key in _frames.Keys.Where(k => k.Item1 == target.Texture || k.Item2 == target.Texture).ToArray())
        {
            _frames.Remove(key);
        }

        Free(target.Texture);
    }

    /// <summary>An empty mesh of this size, for <see cref="Fill"/> to load a piece at a time.</summary>
    public GpuMesh Reserve(int vertexBytes, int indexBytes)
    {
        uint corners = (uint)(indexBytes / 4);
        var mesh = new GpuMesh
        {
            Vertices = Own(Device.VertexBufferCreate((uint)vertexBytes, [], false)),
            Indices = Own(Device.IndexBufferCreate(corners, RD.IndexBufferFormat.Uint32, [], false)),
            Triangles = (int)corners / 3,
        };
        mesh.IndexArray = Own(Device.IndexArrayCreate(mesh.Indices, 0, corners));
        mesh.VertexArray = Array(mesh.Vertices, (uint)(vertexBytes / VertexBytes), _oneInstance);
        return mesh;
    }

    /// <summary>Loads a buffer in pieces, one each time the caller asks for the next.</summary>
    public IEnumerable<int> Fill(Rid buffer, byte[] bytes)
    {
        const int Piece = 6 << 20;
        for (int at = 0; at < bytes.Length; at += Piece)
        {
            int size = Math.Min(Piece, bytes.Length - at);
            Device.BufferUpdate(buffer, (uint)at, (uint)size, bytes.AsSpan(at, size).ToArray());
            yield return size;
        }
    }

    public GpuMesh Mesh(ReadOnlySpan<byte> vertices, ReadOnlySpan<byte> indices, Rid? instances = null)
    {
        uint count = (uint)(vertices.Length / VertexBytes), corners = (uint)(indices.Length / 4);
        var mesh = new GpuMesh
        {
            Vertices = Own(Device.VertexBufferCreate((uint)vertices.Length, vertices.ToArray())),
            Indices = Own(Device.IndexBufferCreate(corners, RD.IndexBufferFormat.Uint32, indices.ToArray())),
            Triangles = (int)corners / 3,
        };
        mesh.IndexArray = Own(Device.IndexArrayCreate(mesh.Indices, 0, corners));
        mesh.VertexArray = Array(mesh.Vertices, count, instances ?? _oneInstance);
        return mesh;
    }

    public Rid Array(Rid vertices, uint count, Rid instances) => Own(Device.VertexArrayCreate(
        count, _sceneFormat, [vertices, vertices, vertices, vertices, vertices, instances, instances, instances]));

    public void Free(GpuMesh? mesh)
    {
        if (mesh is not null)
        {
            Free(mesh.VertexArray, mesh.IndexArray, mesh.Vertices, mesh.Indices);
        }
    }

    public (Rid Buffer, long Format) Frame(Target colour, Target? depth)
    {
        var key = (colour.Texture, depth?.Texture ?? default);
        if (_frames.TryGetValue(key, out var frame))
        {
            return frame;
        }

        Godot.Collections.Array<Rid> parts = depth is null ? [colour.Texture] : [colour.Texture, depth.Texture];
        var buffer = Device.FramebufferCreate(parts);
        return _frames[key] = (buffer, Device.FramebufferGetFormat(buffer));
    }

    /// <summary>A pipeline for drawing with a shader. <paramref name="channels"/> has a bit for each of red, green, blue and alpha.</summary>
    public Rid Pipeline(Rid shader, Blend blend, DepthUse depth, int channels, long frame, bool scene)
    {
        var key = (shader, blend, depth, channels, frame, scene);
        if (_pipelines.TryGetValue(key, out var pipeline))
        {
            return pipeline;
        }

        var attachment = new RDPipelineColorBlendStateAttachment
        {
            WriteR = (channels & 1) != 0, WriteG = (channels & 2) != 0, WriteB = (channels & 4) != 0, WriteA = (channels & 8) != 0,
            EnableBlend = blend != Blend.Replace,
            SrcColorBlendFactor = blend == Blend.Lighten ? RD.BlendFactor.One : RD.BlendFactor.SrcAlpha,
            DstColorBlendFactor = blend == Blend.Alpha ? RD.BlendFactor.OneMinusSrcAlpha : RD.BlendFactor.One,
            SrcAlphaBlendFactor = RD.BlendFactor.One,
            DstAlphaBlendFactor = blend == Blend.Alpha ? RD.BlendFactor.OneMinusSrcAlpha : RD.BlendFactor.One,
            ColorBlendOp = blend == Blend.Lighten ? RD.BlendOperation.Maximum : RD.BlendOperation.Add,
            AlphaBlendOp = blend == Blend.Lighten ? RD.BlendOperation.Maximum : RD.BlendOperation.Add,
        };
        var state = new RDPipelineColorBlendState { Attachments = [attachment] };
        var test = new RDPipelineDepthStencilState
        {
            EnableDepthTest = depth != DepthUse.None, EnableDepthWrite = depth == DepthUse.Write,
            DepthCompareOperator = depth == DepthUse.TestEqual ? RD.CompareOperator.LessOrEqual : RD.CompareOperator.Less,
        };
        return _pipelines[key] = Own(Device.RenderPipelineCreate(shader, frame, scene ? _sceneFormat : -1, RD.RenderPrimitive.Triangles,
            new RDPipelineRasterizationState { CullMode = RD.PolygonCullMode.Disabled }, new RDPipelineMultisampleState(), test, state));
    }

    public Rid Images(Rid shader, uint set, params (int Binding, Rid Texture, Rid Sampler)[] images)
    {
        var uniforms = new Godot.Collections.Array<RDUniform>();
        foreach (var (binding, texture, sampler) in images)
        {
            var uniform = new RDUniform { UniformType = RD.UniformType.SamplerWithTexture, Binding = binding };
            uniform.AddId(sampler);
            uniform.AddId(texture);
            uniforms.Add(uniform);
        }

        return Device.UniformSetCreate(uniforms, shader, set);
    }

    public void Dispose()
    {
        // What depends on something else goes first: Godot frees pipelines and sets with what they use
        foreach (var rid in Enumerable.Reverse(_owned))
        {
            Device.FreeRid(rid);
        }

        _owned.Clear();
        _pipelines.Clear();
        _frames.Clear();
    }
}
