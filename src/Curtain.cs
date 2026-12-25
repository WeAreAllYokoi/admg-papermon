// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using Godot;

namespace PapermonField;

/// <summary>One picture of the weather over the field. It repeats over a window wider than the game's screen. Godot's main thread.</summary>
internal sealed class Curtain
{
    private readonly ImageTexture _picture = ImageTexture.CreateFromImage(Image.CreateEmpty(SkyWeather.Width, SkyWeather.Height, false, Image.Format.Rgba8));
    private readonly TextureRect _place;

    public Curtain(Node parent, Material material)
    {
        _place = new TextureRect
        {
            Texture = _picture, StretchMode = TextureRect.StretchModeEnum.Tile, TextureFilter = CanvasItem.TextureFilterEnum.Nearest, Visible = false,
            MouseFilter = Control.MouseFilterEnum.Ignore, Material = material,
        };
        parent.AddChild(_place);
    }

    /// <summary>Shows these pixels, or nothing.</summary>
    public void Show(byte[]? pixels)
    {
        _place.Visible = pixels is not null;
        if (pixels is not null)
        {
            using var image = Image.CreateFromData(SkyWeather.Width, SkyWeather.Height, false, Image.Format.Rgba8, pixels);
            _picture.Update(image);
        }
    }

    /// <summary>Puts it where the game's own screen is in the middle of a view of this size, in game pixels.</summary>
    public void Fit(float scale, int width, int height)
    {
        int left = Repeat(width - SkyWeather.Width, SkyWeather.Width), top = Repeat(height - SkyWeather.Height, SkyWeather.Height);
        _place.Position = new Vector2(left, top) * scale;
        _place.Size = new Vector2(width - left, height - top);
        _place.Scale = new Vector2(scale, scale);
    }

    private static int Repeat(int spare, int size) => spare <= 0 ? spare / 2 : spare / 2 % size - size;
}
