// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Collections.Concurrent;
using System.IO.Compression;
using System.Text;
using System.Text.Json;
using ADMG101.ModApi;
using ADMG101.ModApi.Godot;
using ADMG101.ModApi.Guest;
using ADMG101.ModApi.Presentation;
using EmeraldExpansion.Sdk;
using Godot;

namespace PapermonField;

/// <summary>
/// The field in the game window: hands the host's description of each frame to <see cref="FieldRenderer"/> and shows its picture.
/// A map with no 3D file, or whose region is turned off, isn't presented, so the game's own picture shows, or another mod's.
/// </summary>
internal sealed class FieldContent : IWorldContent
{
    private const int MapsKept = 8;

    // Fog over the picture. The game draws its characters in front of it, and none of it outside a room
    private const string FogShader = """
        shader_type canvas_item;
        render_mode blend_premul_alpha;
        uniform sampler2D people : filter_nearest;
        void fragment() {
            COLOR = texture(TEXTURE, UV) * (1.0 - texture(people, SCREEN_UV).a);
        }
        """;

    private readonly Mod _mod;
    private readonly ChangedMaps _changed;
    private readonly ConcurrentDictionary<string, (Region Region, FieldEntry Entry)> _maps = [];
    private readonly ConcurrentDictionary<string, string> _keys = [];

    // The ones in _maps that other mods brought ready-made
    private readonly ConcurrentDictionary<string, ReadyMap> _ready = [];
    private readonly ConcurrentDictionary<string, bool> _off = [];
    private readonly ConcurrentDictionary<string, Task<FieldMap>> _loaded = [];
    // What maps share is read once, by whichever needs it first
    private readonly ConcurrentDictionary<string, Lazy<TileAtlas>> _atlases = [];
    private readonly ConcurrentDictionary<string, Lazy<BlockFile>> _models = [];
    private readonly SemaphoreSlim _beside = new(1);
    private readonly ConcurrentDictionary<string, Objects> _objects = [];
    private readonly ChangedField _changes;
    private readonly OwnTiles _ownTiles;
    private readonly MovingThings _things;
    private readonly DayLight _day = new();
    private volatile float _hour = -1;
    private readonly List<string> _recent = [];
    private bool _isAsking;
    private volatile HashSet<string> _wanted = [];
    // As the host counts it for Godot scenes when a scene has no time of its own
    private const double FramesPerSecond = 16777216.0 / 280896;
    private readonly long _started = System.Diagnostics.Stopwatch.GetTimestamp();
    private volatile byte[] _tiles = [];
    private volatile MovingDoor? _door;
    private volatile string? _entering;
    private Task _animating = Task.CompletedTask;
    private Texture2Drd? _picture, _people;
    private TextureRect? _screen;
    private Curtain? _fog, _front;
    private volatile Sky _sky = Sky.Clear;
    private Sky? _shownSky;
    private volatile float _sight = -1;
    private float _shownSight = -1;
    private volatile FarView _far = FarView.None;
    private volatile int _arrow = -1;
    private volatile ushort[]? _floor;
    private volatile Healing? _healing;
    private volatile int _pulse;
    private volatile FieldView _view;
    private readonly Zoom _zoom;
    private readonly ChangingSky _heavens = new();
    private volatile bool _alwaysDay, _still;

    // Petals 1, leaves 2, both 3
    private volatile int _falling;

    // Render thread only
    private readonly HashSet<FieldMap> _uploaded = [];
    private readonly ConcurrentQueue<FieldMap> _ahead = [];
    private FieldRenderer? _renderer;
    private volatile bool _failed, _closed;
    private Rid _shown;

    public FieldContent(Mod mod, ExpansionGame game, LateBuilder builder, ChangedMaps changed)
    {
        (_mod, _changed, _zoom) = (mod, changed, new Zoom(mod));
        (_ownTiles, _things) = (new OwnTiles(game), new MovingThings(mod));
        var names = new Dictionary<string, GameExport>();
        _changes = new ChangedField(mod, builder, key => !_ready.ContainsKey(key) && _maps.TryGetValue(key, out var map) && !_off.GetValueOrDefault(map.Region.Id) ? map : null, Shown,
            Make, map => RenderingServer.CallOnRenderThread(Callable.From(() => Drop(map))), (region, entry) => FileOf(FieldPreparation.FolderOf(mod.CacheFolder, region), entry.File),
            (region, tilesets) => (names.TryGetValue(region.Id, out var known) ? known : names[region.Id] = new GameExport(game, region, [])).PairName(tilesets.First, tilesets.Second));
        foreach (var region in Region.Switched)
        {
            ReadSwitch(region);
        }

        ReadView();
        mod.Settings.Changed += id =>
        {
            ReadView();
            foreach (var region in Region.Switched.Where(r => r.Setting == id))
            {
                ReadSwitch(region);
            }
        };
    }

    // The settings' choices are on, then off
    private void ReadSwitch(Region region) => _off[region.Id] = Chosen(region.Setting) != 0;

    private void ReadView()
    {
        _view = (FieldView)Math.Clamp(Chosen("camera"), 0, 3);
        _alwaysDay = Chosen("time-of-day") == 1;
        _still = Chosen("reduce-motion") == 1;
        _falling = Chosen("falling-petals");
    }

    // A setting that can't be read is at its first choice
    private int Chosen(string setting)
    {
        try
        {
            return (int)_mod.Settings.GetEnum(setting);
        }
        catch (Exception error) when (error is KeyNotFoundException or ArgumentException or InvalidOperationException)
        {
            return 0;
        }
    }

    /// <summary>Offers a region's built maps, each once and as it is now, because a map can be asked for at any moment. Any thread.</summary>
    public void Add(Region region)
    {
        _objects[region.Id] = FieldObject.Load(FieldPreparation.FolderOf(_mod.CacheFolder, region));
        string index = Path.Combine(FieldPreparation.FolderOf(_mod.CacheFolder, region), FieldPreparation.IndexFile);
        var maps = JsonSerializer.Deserialize<Dictionary<string, FieldEntry>>(File.ReadAllText(index)) ?? [];

        // One that mods changed shows as it is now, or in 2D until it's built, and never as it was
        string folder = FieldPreparation.FolderOf(_mod.CacheFolder, region);
        foreach (var map in _changed.Of(region).Maps)
        {
            if (ChangedMaps.Read(folder, map) is { } entry)
            {
                maps[map.World] = entry;
            }
            else if (!_ready.ContainsKey(map.World))
            {
                maps.Remove(map.World);
                _maps.TryRemove(map.World, out _);
            }
        }

        // A map the builder couldn't make has no file and stays in 2D
        foreach (var (key, entry) in maps.Where(m => File.Exists(Path.Combine(folder, m.Value.File + ".field"))))
        {
            _maps[key] = (region, entry);
            _keys[entry.Map] = key;
        }

        _changes.LookAgain();
    }

    /// <summary>Offers the maps that other mods brought ready-made. Call it before any region is added. Game thread.</summary>
    public void Add(IReadOnlyList<ReadyMap> maps)
    {
        foreach (var map in maps)
        {
            _ready[map.World] = map;
            _maps[map.World] = (map.Region, map.Entry);
            _keys[map.World] = map.World;
        }

        foreach (var mod in maps.GroupBy(m => m.Owner))
        {
            _mod.Log.Info($"{mod.Key.Manifest.Id} brings {mod.Count()} maps in 3D.");
        }
    }

    public bool Presents(SceneSample sample) => !_failed && sample.World is { } world && _maps.TryGetValue(world.Id.ToString(), out var map)
        && !_off.GetValueOrDefault(map.Region.Id) && !IsShownByAnother(sample, world.Id.ToString());

    // A mod that has a view of its own for the map it brings keeps it, unless it brings the map for this one too. Two such mods would ask each other without end.
    private bool IsShownByAnother(SceneSample sample, string world)
    {
        if (_isAsking || _ready.ContainsKey(world) || world.StartsWith(GameExport.OwnWorlds, StringComparison.Ordinal))
        {
            return false;
        }

        _isAsking = true;
        try
        {
            return _mod.GetServices<IWorldContent>().Any(content => content != this && content.Presents(sample));
        }
        finally
        {
            _isAsking = false;
        }
    }

    public Node3D CreateRoot()
    {
        _picture = new Texture2Drd();
        _screen = new TextureRect { Texture = _picture, StretchMode = TextureRect.StretchModeEnum.Scale, MouseFilter = Control.MouseFilterEnum.Ignore };
        _screen.SetAnchorsPreset(Control.LayoutPreset.FullRect);
        var layer = new CanvasLayer { Name = "Field" };
        layer.AddChild(_screen);

        _people = new Texture2Drd();
        var air = new ShaderMaterial { Shader = new Godot.Shader { Code = FogShader } };
        air.SetShaderParameter("people", _people);
        _fog = new Curtain(layer, air);
        _front = new Curtain(layer, new CanvasItemMaterial { BlendMode = CanvasItemMaterial.BlendModeEnum.PremultAlpha });
        var root = new Node3D { Name = "Papermon" };
        root.AddChild(layer);

        // A canvas layer doesn't follow its parent's visibility by itself
        root.VisibilityChanged += () => layer.Visible = root.Visible;
        return root;
    }

    public void Prepare(WorldDescription world)
    {
        string key = world.Id.ToString();
        _entering = key;
        Load(key);
    }

    public bool IsReady(WorldDescription world)
    {
        string key = world.Id.ToString();
        TakeChanges(key);
        return Shown(key) is not null && (_ready.ContainsKey(key) || _changes.IsReady(key));
    }

    private FieldMap? Shown(string key) => _loaded.TryGetValue(key, out var map) && map.IsCompletedSuccessfully ? map.Result : null;

    // Puts the map as the game has it now in place of the one before. Godot's main thread.
    private void TakeChanges(string key)
    {
        if (Shown(key) is { } before && _changes.Take(key) is { } map)
        {
            _loaded[key] = Task.FromResult(map);
            RenderingServer.CallOnRenderThread(Callable.From(() => Drop(before)));
        }
    }

    // With the tiles the game has now, so that moving water and flowers go on where they are. When they stand still,
    // no map gets those
    private FieldMap Make(Region region, Field field, string signature)
    {
        var map = new FieldMap(FieldPreparation.FolderOf(_mod.CacheFolder, region), field, pair => Atlas(FieldPreparation.FolderOf(_mod.CacheFolder, region), region, pair), _models) { Signature = signature };
        string pair = field.Meta.Primary;
        byte[] tiles = _tiles;
        if (!_still && tiles.Length > 0 && map.Loaded(pair) is { } loaded && LiveArt.Alike(loaded, tiles))
        {
            map.Repaint(pair, region.PrimaryCount, tiles, loaded);
            map.Painted = tiles;
        }

        return map;
    }

    private Task<FieldMap> Load(string key) => _loaded.GetOrAdd(key, name => Task.Run(async () =>
    {
        var (region, entry) = _maps[name];
        string folder = FieldPreparation.FolderOf(_mod.CacheFolder, region);

        try
        {
            return _ready.TryGetValue(name, out var ready) ? await ready.LoadAsync(_models, _ownTiles).ConfigureAwait(false)
                : new FieldMap(folder, FileOf(folder, entry.File), pair => Atlas(folder, region, pair), _models);
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            // It stays in 2D, as a map that wasn't built does
            _maps.TryRemove(name, out _);
            _mod.Log.Error($"{entry.File} can't be shown in 3D: {error}");
            throw;
        }
    }));

    // A few rooms are built to another depth for each view, in a file of their own
    private string FileOf(string folder, string map)
    {
        string own = $"{map}@{(int)_view}";
        return _view > FieldView.Perspective && File.Exists(Path.Combine(folder, own + ".field")) ? own : map;
    }

    // A map beside the player's is loaded after the one before it, so that they never hold up a map the player enters
    private async Task LoadBesideAsync(string name)
    {
        await _beside.WaitAsync().ConfigureAwait(false);
        try
        {
            if (_wanted.Contains(name))
            {
                _ahead.Enqueue(await Load(name).ConfigureAwait(false));
            }
        }
        catch (Exception error) when (error is IOException or InvalidDataException or UnauthorizedAccessException)
        {
            _mod.Log.Warn($"{name} couldn't be loaded ahead: {error.Message}");
        }
        finally
        {
            _beside.Release();
        }
    }

    private TileAtlas Atlas(string folder, Region region, string pair) => _atlases.GetOrAdd(region.Id + "/" + pair, _ => new Lazy<TileAtlas>(() =>
    {
        using var file = new ZLibStream(File.OpenRead(Path.Combine(folder, pair + ".tiles")), CompressionMode.Decompress);
        using var all = new MemoryStream();
        file.CopyTo(all);
        byte[] bytes = all.ToArray();
        int half = (bytes.Length - LiveArt.Size) / 2;
        return new TileAtlas(32, half / (32 * 1024), bytes[..half], bytes[half..(half * 2)]) { Live = new LiveArt(bytes[(half * 2)..]) };
    })).Value;

    public void Present(SceneSample sample)
    {
        if (_screen is null || _picture is null || sample.World is not { } world || sample.Camera is not { } camera)
        {
            return;
        }

        string key = world.Id.ToString();
        TakeChanges(key);
        if (Shown(key) is not { } map)
        {
            return;
        }

        _changes.Playing = key;
        Keep(key);
        var coming = _changes.Coming(key);
        var size = _screen.GetViewportRect().Size;
        int width = Math.Max(16, (int)size.X), height = Math.Max(16, (int)size.Y);

        // As many whole screen pixels to a game pixel as fit, and as much of the map around it as the window has room for
        float scale = MathF.Max(1, MathF.Floor(MathF.Min(width / 240f, height / 160f)));
        int viewWidth = Even((int)MathF.Ceiling(width / scale)), viewHeight = Even((int)MathF.Ceiling(height / scale));
        var player = sample.Actors.FirstOrDefault(a => a.Role == ActorRole.Player);
        double time = System.Diagnostics.Stopwatch.GetElapsedTime(_started).TotalSeconds;
        // The transition into a battle uses the same lines the cave's darkness does, and brings a mosaic of its own
        bool leaving = sample.Transition.Kind == TransitionKind.Leaving;
        if (!leaving)
        {
            _shownSight = _sight;
        }

        var sky = _sky;
        var (dusk, shade) = _day.At(sky.Drought ? -1 : _hour, time);
        var objects = _objects.GetValueOrDefault(_maps[key].Region.Id, Objects.None);
        var poses = ActorPoses.From(sample.Actors, Door(map), objects, _arrow);
        bool isLow = LowView.Shows(map.Field.Meta, _view);
        var ahead = sky.Ahead;
        if (isLow)
        {
            _zoom.Update(time);
            if (_far is { } far && far.Key == key && player is not null)
            {
                var (x, y) = ActorPoses.Place(player);
                poses.AddRange(far.Waiting.Concat(far.Hidden.Select(p => p with { X = p.X + x, Y = p.Y + y })).Select(p => ActorPoses.Far(p, objects)));
            }
        }

        poses.AddRange(_things.At(map.Things, sample.Time ?? TimeSpan.FromSeconds(sample.Frame / FramesPerSecond)));
        var frame = new FieldFrame(camera.X * 16 - viewWidth / 2f, camera.Y * 16 - viewHeight / 2f, viewWidth, viewHeight, width, height, time, poses)
        {
            Player = player is { Visible: true } ? ActorPoses.Place(player) : null,
            PlayerUnder = player is not null && ActorPoses.IsUnder(player),
            FlashRadius = _shownSight,
            FlashAtPlayer = !_maps[key].Region.Frlg,
            View = _view,
            Zoom = _zoom.Level,
            Still = _still,
            Petals = (_falling & 1) != 0,
            Leaves = (_falling & 2) != 0,
            Healing = _healing,
            Mosaic = leaving ? 0 : _pulse,
            Dusk = dusk,
            Shade = shade,
            FindPeople = sky.Fog is not null && (!isLow || ahead.IsFlat),
            Heavens = isLow ? _heavens.At(ahead.Sky, ahead.Speed, ahead.Flash, ahead.HasBolt, time, _still) : new(),
        };
        if (_floor is { } floor)
        {
            map.Recolour(PyramidFloor.Bank, floor);
        }

        if (!_still)
        {
            Animate(map, _maps[key].Region);
        }

        // The low view lights the land itself, and leaves the sky as it is
        Fall(isLow && !ahead.IsFlat ? Sky.Clear : sky, isLow ? (1, 1, 1) : _still ? sky.Calm : sky.Light, scale, viewWidth, viewHeight);
        RenderingServer.CallOnRenderThread(Callable.From(() => Draw(map, coming, frame)));
    }

    private void Fall(Sky sky, (float R, float G, float B) light, float scale, int width, int height)
    {
        _screen?.SelfModulate = new Color(light.R, light.G, light.B);
        if (!ReferenceEquals(sky, _shownSky))
        {
            _shownSky = sky;
            _fog?.Show(sky.Fog);
            _front?.Show(sky.Front);
        }

        _fog?.Fit(scale, width, height);
        _front?.Fit(scale, width, height);
    }

    private Pose? Door(FieldMap map)
    {
        var (door, tiles) = (_door, _tiles);
        if (door is null || tiles.Length == 0 || map.Art(map.Field.Meta.Primary)?.Live is not { } live)
        {
            return null;
        }

        byte[] lower = live.Picture(door.Lower, tiles);
        byte[] pixels = door.Upper is null ? lower : [.. live.Picture(door.Upper, tiles), .. lower];
        return new Pose(16, pixels.Length / 64, pixels, door.X * 16, door.Y * 16) { Kind = PoseKind.Door };
    }

    /// <summary>Keeps the map tiles the game has now, when it changed any, the door that's moving, the hour and the weather. Game thread, once a frame.</summary>
    public void Watch(FieldWatch watch)
    {
        _ownTiles.Work();
        var grid = watch.Blocks.Read();
        _changes.Watch(grid);
        _sky = watch.Weather.Read();
        _healing = watch.Machine.Read();
        _arrow = watch.Arrow();
        _pulse = watch.Poison.Read();
        _sight = watch.Cave.Read();
        _floor = watch.Pyramid.Read();
        _far = _view == FieldView.Behind && grid is not null ? watch.Far.Read(grid.Key) : FarView.None;
        _hour = _alwaysDay ? -1 : watch.Clock.Read();
        _door = watch.Doors.Read(grid is not null && _maps.TryGetValue(grid.Key, out var here) && here.Region == Region.Johto && Shown(grid.Key)?.Field.Meta.Outdoor == true);
        var now = Guest.Memory.Vram[..(LiveArt.Tiles * 32)];
        if (!now.SequenceEqual(_tiles))
        {
            _tiles = now.ToArray();
        }
    }

    // Repaints beside the game: a frame that comes while the last repaint runs is caught up with by the next
    private void Animate(FieldMap map, Region region)
    {
        byte[] tiles = _tiles;
        if (tiles.Length == 0 || !_animating.IsCompleted || ReferenceEquals(map.Painted, tiles))
        {
            return;
        }

        string pair = map.Field.Meta.Primary;

        // Between a map's load and its first frame, or in a battle, the tiles belong to something else
        if (map.Loaded(pair) is { } loaded && LiveArt.Alike(loaded, tiles))
        {
            byte[] before = map.Painted ?? loaded;
            map.Painted = tiles;
            _animating = Task.Run(() => map.Repaint(pair, region.PrimaryCount, tiles, before));
        }
    }

    private static int Even(int pixels) => pixels + pixels % 2;

    // Keeps the maps around this one ready, so that walking or a door into them shows them at once
    private void Keep(string key)
    {
        if (_recent.Count > 0 && _recent[^1] == key)
        {
            return;
        }

        _recent.Remove(key);
        _recent.Add(key);
        var wanted = new HashSet<string>(_recent.TakeLast(2));
        var ahead = new List<string>();
        foreach (string beside in _maps[key].Entry.Beside)
        {
            if (wanted.Count < MapsKept && _keys.TryGetValue(beside, out string? name) && _maps.ContainsKey(name))
            {
                wanted.Add(name);
                ahead.Add(name);
            }
        }

        _wanted = wanted;
        foreach (string name in ahead)
        {
            _ = Task.Run(() => LoadBesideAsync(name));
        }

        foreach (string old in _loaded.Keys.Where(k => !wanted.Contains(k) && k != _entering).ToArray())
        {
            if (_loaded.TryRemove(old, out var gone))
            {
                _ = DropLoadedAsync(gone);
            }
        }
    }

    private FieldRenderer Start() => new(RenderingServer.GetRenderingDevice(), name => Encoding.UTF8.GetString(_mod.ReadFile("shaders/" + name)));

    /// <summary>Makes the shaders while the game is starting, so that the first map doesn't wait for them.</summary>
    public void Warm() => RenderingServer.CallOnRenderThread(Callable.From(() =>
    {
        try
        {
            if (_renderer is null)
            {
                _renderer = Start();
                _renderer.Warm();
            }
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            _failed = true;
            _mod.Log.Error($"The 3D field can't run on this graphics card, and the game shows in 2D: {error}");
        }
    }));

    // A map that's still being read is let go of once it's there
    private async Task DropLoadedAsync(Task<FieldMap> gone)
    {
        try
        {
            var map = await gone.ConfigureAwait(false);
            RenderingServer.CallOnRenderThread(Callable.From(() => Drop(map)));
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            // It never loaded, and whoever asked for it has logged why
        }
    }

    private void Drop(FieldMap map)
    {
        if (_ahead.Contains(map))
        {
            var rest = _ahead.Where(m => m != map).ToArray();
            _ahead.Clear();
            foreach (var other in rest)
            {
                _ahead.Enqueue(other);
            }
        }

        if (_uploaded.Remove(map))
        {
            map.Dispose();
        }
    }

    private void Draw(FieldMap map, FieldMap? coming, FieldFrame frame)
    {
        if (_failed || _closed || _picture is null)
        {
            return;
        }

        try
        {
            _renderer ??= Start();
            _uploaded.Add(map);
            map.Upload(_renderer.Gpu);
            if (coming is not null)
            {
                _uploaded.Add(coming);
                coming.UploadMore(_renderer.Gpu);
            }
            else if (_ahead.TryPeek(out var next))
            {
                _uploaded.Add(next);
                if (!next.UploadMore(_renderer.Gpu))
                {
                    _ahead.TryDequeue(out _);
                }
            }

            map.Refresh(_renderer.Gpu);

            // Godot must let go of a picture before a change of window size frees it
            if (_shown.IsValid && !_renderer.Fits(frame.Width, frame.Height))
            {
                _picture.TextureRdRid = _shown = default;
                _people?.TextureRdRid = default;
            }

            var picture = _renderer.Draw(map, frame);
            if (picture.Texture != _shown)
            {
                _picture.TextureRdRid = _shown = picture.Texture;
                _people?.TextureRdRid = _renderer.Seen?.Texture ?? default;
            }
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            // From the next frame on, the host shows the game's own picture
            _failed = true;
            _mod.Log.Error($"The 3D field stopped, and the game shows in 2D: {error}");
        }
    }

    /// <summary>
    /// Gives everything back to the graphics card as the game closes, and draws no more. The map stays its own to present: the game would
    /// start to load another mod's view of it, and then never close.
    /// </summary>
    public void Close()
    {
        _closed = true;
        _zoom.Keep();
        Detach();
    }

    public void Detach() => RenderingServer.CallOnRenderThread(Callable.From(() =>
    {
        if (_picture is not null)
        {
            _picture.TextureRdRid = default;
        }

        _people?.TextureRdRid = default;
        foreach (var map in _uploaded)
        {
            map.Dispose();
        }

        _uploaded.Clear();
        _renderer?.Dispose();
        _renderer = null;
        _shown = default;
    }));
}
