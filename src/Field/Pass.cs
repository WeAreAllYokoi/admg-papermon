// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using Godot;

namespace PapermonField;

/// <summary>One use of a shader in a frame: its settings, the images it reads, and what it draws into.</summary>
internal sealed class Pass : IDisposable
{
    private readonly Gpu _gpu;
    private readonly byte[] _settings;
    private readonly Rid _buffer;
    private readonly Dictionary<string, (Rid Texture, Rid Sampler)> _images = [];
    private readonly Dictionary<(Rid, Rid), Rid> _pictures = [];
    private Rid _set;
    private string _made = "";
    private long _list, _format;
    private Target? _target;

    public Pass(Gpu gpu, Shader shader)
    {
        (_gpu, Shader) = (gpu, shader);
        _settings = new byte[shader.SettingsSize];
        _buffer = gpu.Own(gpu.Device.UniformBufferCreate((uint)_settings.Length, _settings));
    }

    public Shader Shader { get; }

    public void Set(string name, params ReadOnlySpan<float> values) => Shader.Set(_settings, name, values);

    public void Set(string name, Target image, bool linear = true) => _images[name] = (image.Texture, linear ? _gpu.Linear : _gpu.Nearest);

    /// <summary>Starts drawing. Nothing may be uploaded until <see cref="End"/>.</summary>
    public void Begin(Target target, Target? depth, Color? clear, bool clearDepth = true)
    {
        var device = _gpu.Device;
        device.BufferUpdate(_buffer, 0, (uint)_settings.Length, _settings);
        string key = string.Join(',', Shader.Images.Select(i => _images[i]));
        if (!_set.IsValid || key != _made || !device.UniformSetIsValid(_set))
        {
            if (_set.IsValid && device.UniformSetIsValid(_set))
            {
                device.FreeRid(_set);
            }

            var uniforms = new Godot.Collections.Array<RDUniform>();
            if (Shader.HasSettings)
            {
                var block = new RDUniform { UniformType = RenderingDevice.UniformType.UniformBuffer, Binding = 0 };
                block.AddId(_buffer);
                uniforms.Add(block);
            }

            for (int i = 0; i < Shader.Images.Count; i++)
            {
                var (texture, sampler) = _images[Shader.Images[i]];
                var image = new RDUniform { UniformType = RenderingDevice.UniformType.SamplerWithTexture, Binding = i + 1 };
                image.AddId(sampler);
                image.AddId(texture);
                uniforms.Add(image);
            }

            _set = uniforms.Count > 0 ? device.UniformSetCreate(uniforms, Shader.Rid, 0) : default;
            _made = key;
        }

        var (frame, format) = _gpu.Frame(target, depth);
        var flags = (clear is null ? 0 : RenderingDevice.DrawFlags.ClearColorAll) | (depth is not null && clearDepth ? RenderingDevice.DrawFlags.ClearDepth : 0);
        (_target, _format) = (target, format);
        _list = device.DrawListBegin(frame, flags, [clear ?? default], 1);
    }

    private void Bind(Blend blend, DepthUse depth, int channels, bool scene, Target picture, bool linear, float tileX, float tileY, bool repeated)
    {
        var device = _gpu.Device;
        device.DrawListBindRenderPipeline(_list, _gpu.Pipeline(Shader.Rid, blend, depth, channels, _format, scene));
        if (_set.IsValid)
        {
            device.DrawListBindUniformSet(_list, _set, 0);
        }

        var sampler = linear ? _gpu.Linear : _gpu.Nearest;
        if (!_pictures.TryGetValue((picture.Texture, sampler), out var set) || !device.UniformSetIsValid(set))
        {
            _pictures[(picture.Texture, sampler)] = set = _gpu.Images(Shader.Rid, 1, (0, picture.Texture, sampler));
        }

        device.DrawListBindUniformSet(_list, set, 1);
        ReadOnlySpan<float> push = [_target!.Width, _target.Height, tileX, tileY, repeated ? BitConverter.UInt32BitsToSingle(1) : 0, 0, 0, 0];
        device.DrawListSetPushConstant(_list, MemoryMarshal.AsBytes(push), 32);
    }

    public void Draw(GpuMesh mesh, Target picture, bool linear, Blend blend, DepthUse depth, int channels = 15, Rid? indices = null)
    {
        Bind(blend, depth, channels, true, picture, linear, 0, 0, false);
        _gpu.Device.DrawListBindVertexArray(_list, mesh.VertexArray);
        _gpu.Device.DrawListBindIndexArray(_list, indices ?? mesh.IndexArray);
        _gpu.Device.DrawListDraw(_list, true, 1);
    }

    /// <summary>Draws a model at each of its places on the map.</summary>
    public void DrawMany(Rid vertices, Rid indices, int count, Target sheet, bool linear, float unit, Blend blend, DepthUse depth, int channels = 15)
    {
        Bind(blend, depth, channels, true, sheet, linear, unit / sheet.Width, unit / sheet.Height, true);
        _gpu.Device.DrawListBindVertexArray(_list, vertices);
        _gpu.Device.DrawListBindIndexArray(_list, indices);
        _gpu.Device.DrawListDraw(_list, true, (uint)count);
    }

    /// <summary>Runs the shader over the whole target.</summary>
    public void Fill(Target picture, bool linear = true, Blend blend = Blend.Replace)
    {
        Bind(blend, DepthUse.None, 15, false, picture, linear, 0, 0, false);
        _gpu.Device.DrawListDraw(_list, false, 1, 3);
    }

    public void End() => _gpu.Device.DrawListEnd();

    public void Dispose()
    {
        if (_set.IsValid && _gpu.Device.UniformSetIsValid(_set))
        {
            _gpu.Device.FreeRid(_set);
        }

        foreach (var set in _pictures.Values.Where(_gpu.Device.UniformSetIsValid))
        {
            _gpu.Device.FreeRid(set);
        }

        _gpu.Free(_buffer);
    }
}
