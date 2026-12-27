// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;

namespace PapermonField;

/// <summary>Flat ground with the pictures of some blocks, for those that nothing is built for yet.</summary>
internal static class FlatGround
{
    private const int Tile = 16;

    /// <summary>A piece with one flat square for each of these cells, as high as the map's own ground is there.</summary>
    /// <param name="map">The map's own file.</param>
    /// <param name="places">The cells, by their place in the grid.</param>
    /// <param name="width">How many cells a row of the grid has.</param>
    /// <param name="cells">The blocks.</param>
    /// <param name="pair">The tilesets they're of, when they aren't the map's own.</param>
    public static PlacedPiece Piece(BlockFile map, IReadOnlyList<int> places, int width, ushort[] cells, string? pair)
    {
        var meta = Field.MetaOf(map);
        var heights = new Dictionary<(int, int), float>();
        var high = map.Values<float>("HIGH");
        for (int i = 0; i + 34 <= high.Length; i += 34)
        {
            heights[((int)high[i], (int)high[i + 1])] = Average(high.Slice(i + 2, 32));
        }

        int across = meta.TextureWidth / Tile, height = (places.Count + across - 1) / across * Tile;
        var vertices = new List<float>();
        var indices = new List<uint>();
        var tiles = new List<ushort>();
        for (int n = 0; n < places.Count; n++)
        {
            int x = places[n] % width, z = places[n] / width, px = n % across * Tile, py = n / across * Tile;
            float y = heights.GetValueOrDefault((x, z));
            float u0 = px / (float)meta.TextureWidth, u1 = (px + Tile) / (float)meta.TextureWidth, v0 = py / (float)height, v1 = (py + Tile) / (float)height;
            uint first = (uint)(n * 4);
            foreach (var (right, down) in new[] { (0, 0), (1, 0), (1, 1), (0, 1) })
            {
                // Its place, its picture, which way it faces, what kind of surface it is, its colour, and where its picture ends
                vertices.AddRange([x + right, y, z + down, right == 0 ? u0 : u1, down == 0 ? v0 : v1, 0, 1, 0, 5, 1, 1, 1, u0, v0, u1, v1]);
            }

            indices.AddRange([first, first + 1, first + 2, first, first + 2, first + 3]);
            tiles.AddRange([(ushort)(cells[places[n]] & MapChanges.Block), (ushort)px, (ushort)py]);
        }

        const float Far = 1e6f;
        var ground = map.Copy();
        ground.Drop("PICS", "TRIM", "INST", "CONT", "RAIS", "GLOW", "DOOR", "LEDG", "PROP");
        ground.Put("VERT", MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(vertices)).ToArray());
        ground.Put("INDX", MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(indices)).ToArray());
        ground.Put("RUNS", MemoryMarshal.AsBytes<float>([0, indices.Count, 0, -Far, Far, -Far, Far, -Far, Far]).ToArray());
        ground.Put("TILE", MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(tiles)).ToArray());
        ground.Put("MODE", new byte[places.Count]);
        ground.Put("META", Field.Describe(meta with
        {
            TextureHeight = height, Pairs = [new PairUse(pair ?? meta.Primary, places.Count)], Pictures = [], Models = [], Feet = [], InFront = null,
        }));
        return new PlacedPiece(ground, [.. places.Select(i => new CellRect(i % width, i / width, i % width + 1, i / width + 1))]) { Flat = true };
    }

    private static float Average(ReadOnlySpan<float> values)
    {
        float sum = 0;
        foreach (float value in values)
        {
            sum += value;
        }

        return sum / values.Length;
    }
}
