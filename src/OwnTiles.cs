// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Collections.Concurrent;
using ADMG101.ModApi;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Maps;

namespace PapermonField;

/// <summary>
/// Puts the game's own tiles into the pictures of ready-made maps, which only point to them, so that no mod has to carry the game's art.
/// The SDK reads the tiles on the game's thread, so a map that loads beside the game waits for its next frame.
/// </summary>
internal sealed class OwnTiles(ExpansionGame game)
{
    private readonly ConcurrentQueue<Action> _asked = [];

    // Game thread only. By the mod and its table, so that each tile is read once
    private readonly Dictionary<(string Mod, string Table), GameTiles> _tiles = [];

    /// <summary>Fills a picture in place. Any thread but the game's: it's done once <see cref="Work"/> has run.</summary>
    /// <param name="table">The Game tiles add-on's table.json, by its place in the mod's package.</param>
    public Task FillAsync(Mod owner, string table, byte[] picture)
    {
        var done = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _asked.Enqueue(() =>
        {
            try
            {
                var key = (owner.Manifest.Id, table);
                if (!_tiles.TryGetValue(key, out var tiles))
                {
                    _tiles[key] = tiles = game.Maps.ReadGameTiles(owner.ReadFile(table));
                }

                tiles.Fill(picture);
                done.SetResult();
            }
            catch (Exception error) when (error is not OutOfMemoryException)
            {
                done.SetException(error);
            }
        });
        return done.Task;
    }

    /// <summary>Fills one picture that was asked for, if any. Game thread, once a frame.</summary>
    public void Work()
    {
        if (_asked.TryDequeue(out var fill))
        {
            fill();
        }
    }
}
