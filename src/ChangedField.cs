// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi;

namespace PapermonField;

/// <summary>A map as the game has it now, made of its own file and the pieces for what changed on it.</summary>
internal sealed record ChangedMap(string Key, FieldMap Map);

/// <summary>
/// Keeps the map being played as the game has it: finds which blocks differ from the map's own, and joins the pieces the setup built
/// for them, away from the game's thread. A change the setup couldn't know, such as a secret base's furniture, shows as flat ground
/// with the block's picture until <see cref="LateBuilder"/> has built it. What that built is kept.
/// </summary>
internal sealed class ChangedField(Mod mod, LateBuilder builder, Func<string, (Region Region, FieldEntry Entry)?> find, Func<string, FieldMap?> shown,
    Func<Region, Field, string, FieldMap> make, Action<FieldMap> drop, Func<Region, FieldEntry, string> fileOf, Func<Region, (uint First, uint Second), string> pairOf)
{
    // Doors and escalators show some blocks for a moment only, which nothing is built for
    private static readonly TimeSpan Lasting = TimeSpan.FromSeconds(.5), Settled = TimeSpan.FromSeconds(1);

    private sealed record Plan(List<PlacedPiece> Pieces, List<int> Flat, List<Cluster> Unknown, string Signature, string? Pair, bool Closed);

    private volatile LiveGrid? _now;
    private volatile LiveGrid? _checked;
    private volatile ChangedMap? _next;
    // How old the blocks have to be, in seconds, for the next look at them, or never
    private volatile float _due = float.PositiveInfinity;
    private volatile bool _again;
    private Task _work = Task.CompletedTask;

    // The worker's own
    private readonly Dictionary<string, BlockFile> _files = [];
    private readonly HashSet<string> _unlike = [];
    private readonly HashSet<(int, ushort)> _flat = [];
    private string _key = "";
    private BlockFile? _base;

    /// <summary>Looks at the blocks the game has now. Game thread, once a frame.</summary>
    public void Watch(LiveGrid? now)
    {
        _now = now;
        if (now is null || !_work.IsCompleted || find(now.Key) is not { } map || shown(now.Key) is null)
        {
            return;
        }

        if (!ReferenceEquals(now, _checked) || _again || now.Age.TotalSeconds > _due)
        {
            _again = false;
            _work = Task.Run(() => Work(now, map.Region, map.Entry));
        }
    }

    /// <summary>Whether the map can show, with the changes it has as the player gets there.</summary>
    public bool IsReady(string key)
    {
        // The game puts a map's blocks there just after it's named, and a game whose blocks can't be read shows the map as it is
        var now = _now;
        return now is null || Playing == key || (now.Key == key && ReferenceEquals(now, _checked) && _next is null);
    }

    /// <summary>Has the blocks looked at again, for when more has been built. Any thread.</summary>
    public void LookAgain() => _again = true;

    /// <summary>The map that's on the screen.</summary>
    public string? Playing { get; set; }

    /// <summary>The map to show from now on, once, when there's another. One that takes the place of a map on the screen has to be on the graphics card first.</summary>
    public FieldMap? Take(string key) => _next is { } next && next.Key == key && (Playing != key || next.Map.Uploaded)
        && Interlocked.CompareExchange(ref _next, null, next) == next ? next.Map : null;

    /// <summary>The map that's next to be put on the graphics card, a little each frame.</summary>
    public FieldMap? Coming(string key) => _next is { } next && next.Key == key ? next.Map : null;

    private void Work(LiveGrid now, Region region, FieldEntry entry)
    {
        try
        {
            if (_key != now.Key)
            {
                (_key, _base) = (now.Key, null);
                _files.Clear();
                _flat.Clear();
            }

            // One that's on its way to the screen is finished first
            if (_next is { } coming && coming.Key == now.Key)
            {
                _again = true;
                return;
            }

            string folder = FieldPreparation.FolderOf(mod.CacheFolder, region);
            var plan = Match(now, folder, region, entry);
            _due = float.PositiveInfinity;
            if (Playing == now.Key && now.Age < Lasting && plan.Flat.Exists(i => !_flat.Contains((i, now.Now.Cells[i]))))
            {
                // What's there stays until it's sure that these blocks do too
                _due = (float)Lasting.TotalSeconds;
                _checked = now;
                return;
            }

            if (shown(now.Key) is { } map && map.Signature != plan.Signature)
            {
                _base ??= new BlockFile(Path.Combine(folder, fileOf(region, entry) + ".field"));
                var pieces = plan.Pieces;
                if (plan.Flat.Count > 0)
                {
                    pieces = [.. pieces, FlatGround.Piece(_base, plan.Flat, now.Own.Width, now.Now.Cells, plan.Pair)];
                    _flat.UnionWith(plan.Flat.Select(i => (i, now.Now.Cells[i])));
                }

                var field = pieces.Count == 0 ? new Field(_base.Copy()) : FieldPieces.Join(_base, pieces, plan.Closed);
                if (Interlocked.Exchange(ref _next, new ChangedMap(now.Key, make(region, field, plan.Signature))) is { } old)
                {
                    drop(old.Map);
                }
            }

            if (plan.Unknown.Count > 0)
            {
                if (now.Age < Settled)
                {
                    _due = (float)Settled.TotalSeconds;
                }
                else
                {
                    builder.Build(region, entry, now, plan.Pair, plan.Unknown, () => _again = true);
                }
            }

            _checked = now;
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            // The map stays as it was
            mod.Log.Error($"{entry.File} can't show what changed on it: {error}");
            _checked = now;
        }
    }

    private Plan Match(LiveGrid now, string folder, Region region, FieldEntry entry)
    {
        if (!now.SameSize)
        {
            var floor = Squares(now, folder);
            if (floor.Pieces.Count == 0 && _unlike.Add(entry.File))
            {
                mod.Log.Warn($"The game has {entry.File} at another size, with none of the floors that are built, so it's shown as it first was.");
            }

            return floor;
        }

        string? pair = now.Tilesets is { } tilesets ? pairOf(region, tilesets) : null;
        ushort[] own = now.Own.Cells, cells = now.Now.Cells;
        int width = now.Own.Width;
        var pieces = new List<PlacedPiece>();
        var signature = new List<string>();
        var single = new HashSet<(int X, int Z)>();
        string named = Path.Combine(folder, entry.Pieces.From ?? entry.File);
        for (int layer = 0; layer < entry.Pieces.Layers.Count && pair is null; layer++)
        {
            int[] places = [.. Enumerable.Range(0, own.Length).Where(i => own[i] != cells[i] && entry.Pieces.LayerOf(own[i], cells[i]) == layer)];
            string file = $"{named}~layer{layer}.field";
            if (places.Length > 0 && File.Exists(file))
            {
                CellRect[] Single(IEnumerable<int> at) => [.. at.Select(i => new CellRect(i % width, i / width, i % width + 1, i / width + 1))];
                var swaps = entry.Pieces.Layers[layer];
                pieces.Add(new PlacedPiece(Read(file), Single(places))
                {
                    Changed = Single(Enumerable.Range(0, own.Length).Where(i => swaps.ContainsKey(own[i] & MapChanges.Block))),
                });
                signature.Add($"layer{layer}:{string.Join(',', places)}");
                single.UnionWith(places.Select(i => (i % width, i / width)));
            }
        }

        var unknown = new List<Cluster>();
        var flat = new List<int>();
        foreach (var cluster in MapChanges.Compare(now.Own, cells, pair, i => single.Contains((i % width, i / width))))
        {
            string file = $"{named}~{cluster.Key}.field", late = Path.Combine(folder, LateBuilder.Folder, $"{Path.GetFileName(named)}~{cluster.Key}.field");
            file = File.Exists(file) ? file : late;
            if (File.Exists(file))
            {
                if (file == late && !_files.ContainsKey(late))
                {
                    LateBuilder.Used(late);
                }

                pieces.Add(new PlacedPiece(Read(file), Without(cluster.Cells, single)));
                signature.Add(cluster.Key);
                continue;
            }

            unknown.Add(cluster);
            for (int i = 0; i < cells.Length; i++)
            {
                if (cluster.Cells.Holds(i % width, i / width) && !single.Contains((i % width, i / width)) && MapChanges.Look(own[i]) != MapChanges.Look(cells[i]))
                {
                    flat.Add(i);
                    signature.Add($"{i}:{cells[i] & MapChanges.Block}");
                }
            }
        }

        return new Plan(pieces, flat, unknown, string.Join(' ', signature), pair, false);
    }

    // A floor of the Battle Pyramid: each square is a map of its own that the setup built
    private Plan Squares(LiveGrid now, string folder)
    {
        var size = FieldPreparation.Square;
        var pieces = new List<PlacedPiece>();
        var signature = new List<string>();
        var square = new ushort[size.X1 * size.Z1];
        for (int z = 0; z + size.Z1 <= now.Now.Height; z += size.Z1)
        {
            for (int x = 0; x + size.X1 <= now.Now.Width; x += size.X1)
            {
                for (int row = 0; row < size.Z1; row++)
                {
                    now.Now.Cells.AsSpan((z + row) * now.Now.Width + x, size.X1).CopyTo(square.AsSpan(row * size.X1));
                }

                string key = MapChanges.SquareKey(square), file = Path.Combine(folder, key + ".field");
                if (File.Exists(file))
                {
                    pieces.Add(new PlacedPiece(Read(file), [size.Moved(x, z)], x, z));
                    signature.Add($"{x},{z}:{key}");
                }
            }
        }

        return new Plan(pieces, [], [], string.Join(' ', signature), null, true);
    }

    private BlockFile Read(string file)
    {
        if (!_files.TryGetValue(file, out var piece))
        {
            _files[file] = piece = new BlockFile(file);
        }

        return piece;
    }

    /// <summary>These cells without some single ones, as few rectangles.</summary>
    private static CellRect[] Without(CellRect cells, HashSet<(int X, int Z)> holes)
    {
        var done = new List<CellRect>();
        var open = new List<CellRect>();
        for (int z = cells.Z0; z < cells.Z1; z++)
        {
            var row = new List<CellRect>();
            for (int x = cells.X0; x < cells.X1; x++)
            {
                if (holes.Contains((x, z)))
                {
                    continue;
                }

                if (row.Count > 0 && row[^1].X1 == x)
                {
                    row[^1] = row[^1] with { X1 = x + 1 };
                }
                else
                {
                    row.Add(new CellRect(x, z, x + 1, z + 1));
                }
            }

            // A run of cells right under the same run goes on with it
            var next = row.ConvertAll(run => open.Find(o => o.X0 == run.X0 && o.X1 == run.X1) is { Z1: > 0 } above && above.Z1 == z ? above with { Z1 = z + 1 } : run);
            done.AddRange(open.Where(o => !next.Exists(n => n.X0 == o.X0 && n.X1 == o.X1 && n.Z0 == o.Z0)));
            open = next;
        }

        return [.. done, .. open];
    }
}
