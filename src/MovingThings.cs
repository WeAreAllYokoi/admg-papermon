// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi;

namespace PapermonField;

/// <summary>
/// Asks mods where their moving things are. A mod provides a <c>Func&lt;TimeSpan, (float X, float Y, float Height)?&gt;</c> for each.
/// It's given the time that scenes go by, and gives the thing's place in squares from the map's top left corner, and how high it is above the
/// ground there, or null while it isn't there.
/// </summary>
internal sealed class MovingThings(Mod mod)
{
    private readonly HashSet<string> _broken = [], _missing = [];

    /// <summary>One thing from its file. What's wrong with it is found here, where it costs only its map the 3D.</summary>
    public static MovingThing Read(Mod owner, string name, BlockFile file)
    {
        string key = ModKey.Of(owner.Manifest.Id, name).ToString();
        var shape = new FieldObject(file, name);
        return shape.Width is > 0 and <= Poses.WidestPicture && shape.Height is > 0 and <= Poses.WidestPicture && shape.Picture.Length == shape.Width * shape.Height * 4
            ? new MovingThing(key, shape)
            : throw new InvalidDataException($"The picture of {name} isn't {shape.Width} by {shape.Height} RGBA pixels, or is more than {Poses.WidestPicture} wide or high.");
    }

    /// <summary>The things of a map as they are at a time. Godot's main thread, once a picture.</summary>
    public IEnumerable<Pose> At(IReadOnlyList<MovingThing> things, TimeSpan time)
    {
        foreach (var (key, shape) in things)
        {
            if (Place(key, time) is { } at)
            {
                yield return new Pose(shape.Width, shape.Height, shape.Picture, at.X * 16, at.Y * 16) { Solid = shape, OffsetY = -at.Height * 16 };
            }
        }
    }

    // One that fails isn't shown or asked again, and the map stays
    private (float X, float Y, float Height)? Place(string key, TimeSpan time)
    {
        if (_broken.Contains(key))
        {
            return null;
        }

        if (!mod.Providers.TryGetKeyed<Func<TimeSpan, (float X, float Y, float Height)?>>(ModKey.Parse(key), out var place, out _))
        {
            if (_missing.Add(key))
            {
                mod.Log.Warn($"{key} isn't shown: its mod doesn't provide a Func<TimeSpan, (float X, float Y, float Height)?> under that name.");
            }

            return null;
        }

        try
        {
            return place(time);
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            _broken.Add(key);
            mod.Log.Error($"{key} can't say where it is, and isn't shown: {error}");
            return null;
        }
    }
}
