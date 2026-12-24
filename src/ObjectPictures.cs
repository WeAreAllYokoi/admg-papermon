// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Text;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>
/// Reads the pictures of the things that stand on the map as characters do, such as item balls, boulders and signs, from the
/// player's own game. Papermon knows each by its number in FireRed and makes a solid shape of its picture. Emerald's own trees,
/// rocks and boulders are made the same way as FireRed's.
/// </summary>
internal static class ObjectPictures
{
    public const string FlatFile = "flat.txt";
    private const int Ferry = 108, Liner = 151;

    private static readonly (string Name, int Shape)[] Solid =
    [
        ("PokeBall", 92), ("TownMap", 93), ("Pokedex", 94), ("CuttableTreeFrlg", 95), ("CuttableTree", 95), ("BreakableRockFrlg", 96),
        ("BreakableRock", 96), ("PushableBoulderFrlg", 97), ("PushableBoulder", 97), ("FossilFrlg", 98), ("Fossil", 98), ("Ruby", 99),
        ("Sapphire", 100), ("OldAmber", 101), ("GymSign", 102), ("Sign", 103), ("TrainerTips", 104), ("Clipboard", 105),
        ("Meteorite", 106), ("LaprasDoll", 107), ("Seagallop", Ferry), ("SSAnne", Liner),
    ];

    // Width and height by an object's shape and size in OAM
    private static readonly (int W, int H)[] Dimensions =
        [(8, 8), (16, 16), (32, 32), (64, 64), (16, 8), (32, 8), (32, 16), (64, 32), (8, 16), (8, 32), (16, 32), (32, 64)];

    /// <summary>Writes objects.lua and its pictures for the builder, and the list of pictures that aren't of anyone alive.</summary>
    public static void Write(ExpansionGame game, string folder)
    {
        string pictures = Path.Combine(folder, "objects");
        Directory.CreateDirectory(pictures);
        var palettes = Palettes(game);
        var lua = new StringBuilder("return {");
        foreach (var (name, shape) in Solid)
        {
            if (game.Symbols.TryGetAddress("gObjectEventGraphicsInfo_" + name, out uint at)
                && Read(new ObjectEventGraphicsInfoView(at), palettes) is var (pixels, width, height))
            {
                // Expansion's item ball is the lower half of a taller picture
                string key = FieldObject.KeyOf(pixels);
                int cut = height == 32 && width == 16 && shape != 102 && !pixels.AsSpan(0, width * 16 * 4).ContainsAnyExcept((byte)0) ? 16 : 0;
                File.WriteAllBytes(Path.Combine(pictures, name + ".rgba"), pixels[(cut * width * 4)..]);
                lua.Append(CultureInfo.InvariantCulture, $"{{name=\"{name}\",id={shape},w={width},h={height - cut},key=\"{key}\"}},\n");
            }
        }

        File.WriteAllText(Path.Combine(folder, "objects.lua"), lua.Append('}').ToString());
        File.WriteAllLines(Path.Combine(folder, FlatFile), Flat(game, palettes).Distinct());
    }

    // The table ends where its pointers do
    private static IEnumerable<string> Flat(ExpansionGame game, Dictionary<uint, ushort[]> palettes)
    {
        if (!game.Symbols.TryGetAddress("gObjectEventGraphicsInfoPointers", out uint table))
        {
            yield break;
        }

        for (uint i = 0; Guest.Memory.Read32(table + i * 4) is >= 0x08000000 and < 0x0A000000 and var at; i++)
        {
            var info = new ObjectEventGraphicsInfoView(at);
            if (info.Inanimate != 0 && Read(info, palettes) is var (pixels, _, _))
            {
                yield return FieldObject.KeyOf(pixels);
            }
        }
    }

    // Palette tags are 16 bits
    private const int MostPalettes = 0x10000;

    private static Dictionary<uint, ushort[]> Palettes(ExpansionGame game)
    {
        var found = new Dictionary<uint, ushort[]>();
        if (game.Symbols.TryGetAddress("sObjectEventSpritePalettes", out uint table))
        {
            for (int i = 0; i < MostPalettes && new SpritePaletteView(SpritePaletteView.ElementAt(table, i).Address) is { Data: not 0 } palette; i++)
            {
                found.TryAdd(palette.Tag & 0xFFFF, [.. Enumerable.Range(0, 16).Select(c => Guest.Memory.Read16(palette.Data + (uint)c * 2))]);
            }
        }

        return found;
    }

    // A thing's first picture, which is the one it has while nothing happens to it
    private static (byte[] Pixels, int Width, int Height)? Read(ObjectEventGraphicsInfoView info, Dictionary<uint, ushort[]> palettes)
    {
        int width = info.Width, height = info.Height;
        if (info.Images == 0 || info.CompressionMode != 0 || width is <= 0 or > 128 || height is <= 0 or > 128
            || !palettes.TryGetValue(info.PaletteTag, out ushort[]? palette)
            || !Guest.Memory.TryGetSpan(new SpriteFrameImageView(info.Images).Data, width * height / 2, out var tiles))
        {
            return null;
        }

        var pixels = new byte[width * height * 4];
        foreach (var (x, y, w, h, first) in Parts(info, width, height))
        {
            for (int j = 0; j < h; j++)
            {
                for (int i = 0; i < w; i++)
                {
                    int tile = first + j / 8 * (w / 8) + i / 8, at = tile * 32 + j % 8 * 4 + i % 8 / 2, to = ((y + j) * width + x + i) * 4;
                    int ink = at < tiles.Length ? tiles[at] >> i % 2 * 4 & 15 : 0;
                    if (ink != 0 && x + i < width && y + j < height)
                    {
                        (pixels[to], pixels[to + 1], pixels[to + 2], pixels[to + 3]) =
                            (Widen(palette[ink]), Widen(palette[ink] >> 5), Widen(palette[ink] >> 10), 255);
                    }
                }
            }
        }

        return (pixels, width, height);
    }

    // The pieces a picture is put together from, when it has any
    private static List<(int X, int Y, int W, int H, int Tile)> Parts(ObjectEventGraphicsInfoView info, int width, int height)
    {
        var parts = new List<(int X, int Y, int W, int H, int Tile)>();
        if (info.SubspriteTables != 0)
        {
            var table = new SubspriteTableView(info.SubspriteTables);
            for (uint i = 0; i < table.SubspriteCount && table.Subsprites != 0; i++)
            {
                uint at = table.Subsprites + i * 4;
                int bits = Guest.Memory.Read16(at + 2), shape = bits & 3;
                var (w, h) = Dimensions[Math.Min(shape, 2) * 4 + (bits >> 2 & 3)];
                parts.Add(((sbyte)Guest.Memory.Read8(at), (sbyte)Guest.Memory.Read8(at + 1), w, h, bits >> 4 & 0x3FF));
            }
        }

        if (parts.Count == 0)
        {
            return [(0, 0, width, height, 0)];
        }

        int left = parts.Min(p => p.X), top = parts.Min(p => p.Y);
        return parts.Max(p => p.X + p.W) - left == width && parts.Max(p => p.Y + p.H) - top == height
            ? [.. parts.Select(p => (p.X - left, p.Y - top, p.W, p.H, p.Tile))] : [(0, 0, width, height, 0)];
    }

    private static byte Widen(int channel) => (byte)(((channel & 31) * 255 + 15) / 31);
}
