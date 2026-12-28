// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace PapermonField;

/// <summary>A thing on the map that Papermon gives a solid shape: an item ball, a boulder, a sign, a ship.</summary>
internal sealed class FieldObject
{
    private sealed record About(string Key, int Width, int Height, float Shadow, bool Ship);

    private static readonly JsonSerializerOptions Names = new(JsonSerializerDefaults.Web);
    private readonly About _about;

    public FieldObject(string path) : this(new BlockFile(path), path)
    {
    }

    /// <param name="name">What to call it when it has no description.</param>
    public FieldObject(BlockFile file, string name)
    {
        File = file;
        _about = JsonSerializer.Deserialize<About>(File.Bytes("META"), Names) ?? throw new InvalidDataException($"{name} has no description.");
        Picture = File.Bytes("ARTS");
    }

    public BlockFile File { get; }

    /// <summary>The picture its shape is made from. Any other picture, as while a rock breaks, is shown as it is.</summary>
    public string Key => _about.Key;

    public byte[] Picture { get; }

    public int Width => _about.Width;

    public int Height => _about.Height;

    /// <summary>How wide its shadow is where it touches the ground, or 0 for none.</summary>
    public float Shadow => _about.Shadow;

    public bool Ship => _about.Ship;

    /// <summary>The shapes and the lifeless pictures a region's setup made.</summary>
    public static Objects Load(string folder)
    {
        string shapes = Path.Combine(folder, "objects"), flat = Path.Combine(folder, "flat.txt");
        var all = new Dictionary<string, FieldObject>();
        foreach (string path in Directory.Exists(shapes) ? Directory.EnumerateFiles(shapes, "*.object") : [])
        {
            var thing = new FieldObject(path);
            all.TryAdd(thing.Key, thing);
        }

        return new Objects(all, System.IO.File.Exists(flat) ? [.. System.IO.File.ReadLines(flat)] : []);
    }

    /// <summary>What tells one picture from another: its size and every pixel that shows.</summary>
    public static string KeyOf(ReadOnlySpan<byte> rgba)
    {
        ulong hash = 14695981039346656037;
        foreach (uint pixel in MemoryMarshal.Cast<byte, uint>(rgba))
        {
            hash = (hash ^ (pixel >> 24 == 0 ? 0 : pixel)) * 1099511628211;
        }

        return string.Create(CultureInfo.InvariantCulture, $"{rgba.Length / 4}-{hash:x16}");
    }
}

/// <summary>A solid thing that a mod moves about its ready-made map, such as a train or a lift.</summary>
/// <param name="Key">What its mod provides its place under: the mod's id, a colon and the thing's name.</param>
internal sealed record MovingThing(string Key, FieldObject Shape);

/// <summary>Solid shapes by the picture they stand for, and the pictures of lifeless things that stay flat.</summary>
internal sealed record Objects(Dictionary<string, FieldObject> Solid, HashSet<string> Flat)
{
    public static readonly Objects None = new([], []);
}
