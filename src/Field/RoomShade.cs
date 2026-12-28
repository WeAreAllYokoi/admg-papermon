// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// Lets a room or cave be darker. Papermon darkens only the outdoors, at night. With this change to light.glsl, a map with a
/// <see cref="FieldMeta.Shade"/> of its own is darkened the same way, and one without stays as it is.
/// </summary>
internal static class RoomShade
{
    public static string Into(string light)
    {
        const string Outside = "if (indoors<.5) light*=1.-timeShade;", Left = "indoors<.5 ? 1.-timeShade : vec3(1.)";
        return light.Split(Outside).Length == 3 && light.Split(Left).Length == 2
            ? light.Replace(Outside, "light*=1.-timeShade;", StringComparison.Ordinal).Replace(Left, "1.-timeShade", StringComparison.Ordinal)
            : throw new InvalidDataException("Papermon's light.glsl has changed: the night's shade isn't where it was.");
    }
}
