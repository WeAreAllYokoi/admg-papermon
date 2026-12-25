// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using RD = Godot.RenderingDevice;

namespace PapermonField;

/// <summary>The pictures that a frame of one size is drawn into. What's blurred, misted or reflected is a quarter as wide and as high.</summary>
internal sealed class Screens(Gpu gpu, int width, int height)
{
    public const RD.DataFormat Rgba = RD.DataFormat.R8G8B8A8Unorm;

    public int Width => width;

    public int Height => height;

    public Target View { get; } = gpu.Picture(width, height, Rgba);

    public Target Depth { get; } = gpu.Picture(width, height, RD.DataFormat.D32Sfloat);

    /// <summary>What's shown in the end, and the scenery alone while it's pixelated.</summary>
    public Target Final { get; } = gpu.Picture(width, height, Rgba);

    /// <summary>Where the characters and the game's other sprites are seen, and where nothing is, in its alpha.</summary>
    public Target People { get; } = gpu.Picture(width, height, Rgba);

    public Target Ping { get; } = gpu.Picture((width + 3) / 4, (height + 3) / 4, Rgba);

    public Target Pong { get; } = gpu.Picture((width + 3) / 4, (height + 3) / 4, Rgba);

    public Target Volume { get; } = gpu.Picture((width + 3) / 4, (height + 3) / 4, RD.DataFormat.R16G16B16A16Sfloat);

    public Target Reflected { get; } = gpu.Picture((width + 3) / 4, (height + 3) / 4, Rgba);

    public Target ReflectedDepth { get; } = gpu.Picture((width + 3) / 4, (height + 3) / 4, RD.DataFormat.D32Sfloat);

    public void Free()
    {
        foreach (var picture in new[] { View, Depth, Final, People, Ping, Pong, Volume, Reflected, ReflectedDepth })
        {
            gpu.Free(picture);
        }
    }
}
