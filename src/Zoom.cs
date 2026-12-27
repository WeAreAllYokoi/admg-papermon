// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using ADMG101.ModApi;
using ADMG101.ModApi.Input;

namespace PapermonField;

/// <summary>How far the low view is zoomed out: moved while a button is held, and kept for the next time the game runs. Godot's main thread.</summary>
internal sealed class Zoom
{
    // From one end to the other, in seconds, and how quickly the picture follows
    private const float Travel = 1.8f, Follow = 9, LongestFrame = .1f;
    private const string File = "zoom.txt";
    private readonly Mod _mod;
    private readonly ModKey _in, _out;
    private readonly string _path;
    private float _wanted, _kept;
    private double _before;

    public Zoom(Mod mod)
    {
        _mod = mod;
        (_in, _out) = (ModKey.Parse(mod.Manifest.Id + ":zoom-in"), ModKey.Parse(mod.Manifest.Id + ":zoom-out"));
        mod.Input.Declare(mod, new InputAction(_in, "Zoom in", Controls("key:=", "key:Keypad +", "pad:y"), Global: true));
        mod.Input.Declare(mod, new InputAction(_out, "Zoom out", Controls("key:-", "key:Keypad -", "pad:x"), Global: true));
        _path = Path.Combine(mod.CacheFolder, File);
        Level = _wanted = _kept = Read();
    }

    /// <summary>From 0, near and low, to 1, far and high.</summary>
    public float Level { get; private set; }

    /// <summary>Follows the buttons, when the low view is on screen.</summary>
    /// <param name="now">The time in seconds.</param>
    public void Update(double now)
    {
        float passed = Math.Clamp((float)(now - _before), 0, LongestFrame);
        _before = now;
        int way = (_mod.Input.IsDown(_out) ? 1 : 0) - (_mod.Input.IsDown(_in) ? 1 : 0);
        _wanted = Math.Clamp(_wanted + way * passed / Travel, 0, 1);
        Level = MathF.Abs(_wanted - Level) < .0005f ? _wanted : Level + (_wanted - Level) * (1 - MathF.Exp(-passed * Follow));
        if (way == 0 && Level == _wanted)
        {
            Keep();
        }
    }

    /// <summary>Keeps it for the next time, if it has changed.</summary>
    public void Keep()
    {
        if (_wanted == _kept)
        {
            return;
        }

        // Not tried again for the same zoom when it fails
        _kept = _wanted;
        try
        {
            System.IO.File.WriteAllText(_path, _wanted.ToString(CultureInfo.InvariantCulture));
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            _mod.Log.Warn($"The zoom couldn't be kept: {error.Message}");
        }
    }

    private float Read()
    {
        try
        {
            return System.IO.File.Exists(_path) && float.TryParse(System.IO.File.ReadAllText(_path), CultureInfo.InvariantCulture, out float level) && float.IsFinite(level)
                ? Math.Clamp(level, 0, 1) : LowView.StartZoom;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            return LowView.StartZoom;
        }
    }

    private static InputControl[] Controls(params string[] names) => [.. names.Select(name => new InputControl(name))];
}
