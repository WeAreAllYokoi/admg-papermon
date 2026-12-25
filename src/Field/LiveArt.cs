// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>What a tileset pair's blocks are made of, for repainting the ones whose tiles the game animates.</summary>
internal sealed class LiveArt
{
    public const int Tiles = 1024, Size = Tiles * 32 + Tiles * 16 + 512;
    private const int TileBytes = 32;
    private readonly ushort[] _blocks;
    private readonly uint[] _colours;

    /// <param name="bytes">The tiles, then eight entries a block, then sixteen palettes.</param>
    public LiveArt(byte[] bytes)
    {
        First = bytes[..(Tiles * TileBytes)];
        _blocks = MemoryMarshal.Cast<byte, ushort>(bytes.AsSpan(Tiles * TileBytes, Tiles * 16)).ToArray();
        _colours = [.. MemoryMarshal.Cast<byte, ushort>(bytes.AsSpan(Tiles * (TileBytes + 16), 512)).ToArray().Select(Colour)];
    }

    /// <summary>The tiles as they are before the game animates any, which is how the builder painted the maps.</summary>
    public byte[] First { get; }

    private static uint Colour(ushort c) => Widen(c) | Widen(c >> 5) << 8 | Widen(c >> 10) << 16 | 0xFF000000;

    /// <summary>What each colour of one of this pair's palettes becomes in another palette.</summary>
    public Dictionary<uint, uint> Swaps(int bank, ReadOnlySpan<ushort> colours)
    {
        var swaps = new Dictionary<uint, uint>();
        for (int ink = 1; ink < colours.Length; ink++)
        {
            swaps[_colours[bank * colours.Length + ink]] = Colour(colours[ink]);
        }

        return swaps;
    }

    private static uint Widen(int channel) => (uint)(((channel & 31) * 255 + 15) / 31);

    /// <summary>
    /// Whether most tiles are the same, so that <paramref name="now"/> is this tileset with some of its tiles animated. Tiles the
    /// tileset leaves empty don't count: they are as empty in a set that isn't loaded yet.
    /// </summary>
    public static bool Alike(byte[] first, byte[] now)
    {
        int same = 0, used = 0;
        for (int tile = 0; tile < Tiles; tile++)
        {
            var art = first.AsSpan(tile * TileBytes, TileBytes);
            if (art.ContainsAnyExcept((byte)0))
            {
                used++;
                same += art.SequenceEqual(now.AsSpan(tile * TileBytes, TileBytes)) ? 1 : 0;
            }
        }

        return same > used / 2;
    }

    /// <summary>The blocks with a changed tile among the first <paramref name="count"/>, as they look now.</summary>
    public Dictionary<int, uint[]> Changed(byte[] now, byte[] before, int count)
    {
        var tiles = new HashSet<int>();
        for (int tile = 0; tile < count; tile++)
        {
            if (!now.AsSpan(tile * TileBytes, TileBytes).SequenceEqual(before.AsSpan(tile * TileBytes, TileBytes)))
            {
                tiles.Add(tile);
            }
        }

        var blocks = new Dictionary<int, uint[]>();
        for (int block = 0; block < Tiles && tiles.Count > 0; block++)
        {
            bool uses = false;
            for (int part = 0; part < 8; part++)
            {
                uses |= tiles.Contains(_blocks[block * 8 + part] & 0x3FF);
            }

            if (uses)
            {
                blocks[block] = Draw(block, now, count);
            }
        }

        return blocks;
    }

    /// <summary>Four tiles as a 16 by 16 picture in this pair's colours, as RGBA.</summary>
    public byte[] Picture(ReadOnlySpan<ushort> entries, byte[] now)
    {
        var pixels = new uint[256];
        for (int part = 0; part < 4; part++)
        {
            int entry = entries[part], tile = entry & 0x3FF, bank = entry >> 12;
            for (int y = 0; y < 8; y++)
            {
                for (int x = 0; x < 8; x++)
                {
                    int px = (entry & 0x400) != 0 ? 7 - x : x, py = (entry & 0x800) != 0 ? 7 - y : y;
                    int ink = now[tile * TileBytes + py * 4 + px / 2] >> px % 2 * 4 & 15;
                    pixels[(part / 2 * 8 + y) * 16 + part % 2 * 8 + x] = _colours[ink == 0 ? 0 : bank * 16 + ink];
                }
            }
        }

        return MemoryMarshal.AsBytes(pixels.AsSpan()).ToArray();
    }

    // Tiles past the shared ones belong to this pair and stay as they were loaded
    private uint[] Draw(int block, byte[] now, int shared)
    {
        var pixels = new uint[256];
        for (int part = 0; part < 8; part++)
        {
            int entry = _blocks[block * 8 + part], tile = entry & 0x3FF, bank = entry >> 12;
            byte[] tiles = tile < shared ? now : First;
            for (int y = 0; y < 8; y++)
            {
                for (int x = 0; x < 8; x++)
                {
                    int px = (entry & 0x400) != 0 ? 7 - x : x, py = (entry & 0x800) != 0 ? 7 - y : y;
                    int ink = tiles[tile * TileBytes + py * 4 + px / 2] >> px % 2 * 4 & 15;
                    if (ink != 0 || part < 4)
                    {
                        pixels[(part % 4 / 2 * 8 + y) * 16 + part % 2 * 8 + x] = _colours[ink == 0 ? 0 : bank * 16 + ink];
                    }
                }
            }
        }

        return pixels;
    }
}
