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
/// A map that isn't built, or whose region is turned off, isn't presented, so the game's own picture shows.
/// </summary>
internal sealed class FieldContent : IWorldContent
{
    private const int MapsKept = 8;
    private readonly Mod _mod;
    private readonly ConcurrentDictionary<string, (Region Region, FieldEntry Entry)> _maps = [];
    private readonly ConcurrentDictionary<string, string> _keys = [];
    private readonly ConcurrentDictionary<string, bool> _off = [];
    private readonly ConcurrentDictionary<string, Task<FieldMap>> _loaded = [];
    // What maps share is read once, by whichever needs it first
    private readonly ConcurrentDictionary<string, Lazy<TileAtlas>> _atlases = [];
    private readonly ConcurrentDictionary<string, Lazy<BlockFile>> _models = [];
    private readonly SemaphoreSlim _beside = new(1);
    private readonly ConcurrentDictionary<string, Objects> _objects = [];
    private readonly ChangedField _changes;
    private readonly DayLight _day = new();
    private volatile float _hour = -1;
    private readonly List<string> _recent = [];
    private volatile HashSet<string> _wanted = [];
    private readonly long _started = System.Diagnostics.Stopwatch.GetTimestamp();
    private volatile byte[] _tiles = [];
    private volatile MovingDoor? _door;
    private volatile string? _entering;
    private Task _animating = Task.CompletedTask;
    private Texture2Drd? _picture;
    private TextureRect? _screen, _overlay;
    private ImageTexture? _falling;
    private volatile Sky _sky = Sky.Clear;
    private Sky? _shownSky;
    private volatile float _sight = -1;
    private float _shownSight = -1;
    private volatile ushort[]? _floor;
    private volatile Healing? _healing;
    private volatile int _pulse;
    private volatile FieldView _view;
    private volatile bool _alwaysDay;

    // Render thread only
    private readonly HashSet<FieldMap> _uploaded = [];
    private readonly ConcurrentQueue<FieldMap> _ahead = [];
    private FieldRenderer? _renderer;
    private volatile bool _failed;
    private Rid _shown;

    public FieldContent(Mod mod, ExpansionGame game, LateBuilder builder)
    {
        _mod = mod;
        var names = new Dictionary<string, GameExport>();
        _changes = new ChangedField(mod, builder, key => _maps.TryGetValue(key, out var map) && !_off.GetValueOrDefault(map.Region.Id) ? map : null, Shown,
            Make, map => RenderingServer.CallOnRenderThread(Callable.From(() => Drop(map))), (region, entry) => FileOf(FieldPreparation.FolderOf(mod.CacheFolder, region), entry.File),
            (region, tilesets) => (names.TryGetValue(region.Id, out var known) ? known : names[region.Id] = new GameExport(game, region)).PairName(tilesets.First, tilesets.Second));
        foreach (var region in new[] { Region.Kanto, Region.Hoenn })
        {
            ReadSwitch(region);
        }

        ReadView();
        mod.Settings.Changed += id =>
        {
            ReadView();
            foreach (var region in new[] { Region.Kanto, Region.Hoenn }.Where(r => r.Setting == id))
            {
                ReadSwitch(region);
            }
        };
    }

    // The settings' choices are on, then off
    private void ReadSwitch(Region region) => _off[region.Id] = Chosen(region.Setting) != 0;

    private void ReadView()
    {
        _view = (FieldView)Math.Clamp(Chosen("camera"), 0, 2);
        _alwaysDay = Chosen("time-of-day") == 1;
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

    /// <summary>Offers a region's built maps. Any thread.</summary>
    public void Add(Region region)
    {
        _objects[region.Id] = FieldObject.Load(FieldPreparation.FolderOf(_mod.CacheFolder, region));
        string index = Path.Combine(FieldPreparation.FolderOf(_mod.CacheFolder, region), FieldPreparation.IndexFile);
        var maps = JsonSerializer.Deserialize<Dictionary<string, FieldEntry>>(File.ReadAllText(index)) ?? [];
        foreach (var (key, entry) in maps)
        {
            // A map the builder couldn't make has no file and stays in 2D
            if (File.Exists(Path.Combine(FieldPreparation.FolderOf(_mod.CacheFolder, region), entry.File + ".field")))
            {
                _maps[key] = (region, entry);
                _keys[entry.File] = key;
            }
        }
    }

    public bool Presents(SceneSample sample) => !_failed && sample.World is { } world && _maps.TryGetValue(world.Id.ToString(), out var map)
        && !_off.GetValueOrDefault(map.Region.Id);

    public Node3D CreateRoot()
    {
        _picture = new Texture2Drd();
        _screen = new TextureRect { Texture = _picture, StretchMode = TextureRect.StretchModeEnum.Scale, MouseFilter = Control.MouseFilterEnum.Ignore };
        _screen.SetAnchorsPreset(Control.LayoutPreset.FullRect);
        var layer = new CanvasLayer { Name = "Field" };
        layer.AddChild(_screen);

        // The weather repeats over a window wider than the game's screen
        _falling = ImageTexture.CreateFromImage(Image.CreateEmpty(SkyWeather.Width, SkyWeather.Height, false, Image.Format.Rgba8));
        _overlay = new TextureRect
        {
            Texture = _falling, StretchMode = TextureRect.StretchModeEnum.Tile, TextureFilter = CanvasItem.TextureFilterEnum.Nearest, Visible = false,
            MouseFilter = Control.MouseFilterEnum.Ignore, Material = new CanvasItemMaterial { BlendMode = CanvasItemMaterial.BlendModeEnum.PremultAlpha },
        };
        layer.AddChild(_overlay);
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
        return Shown(key) is not null && _changes.IsReady(key);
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

    // With the tiles the game has now, so that moving water and flowers go on where they are
    private FieldMap Make(Region region, Field field, string signature)
    {
        var map = new FieldMap(FieldPreparation.FolderOf(_mod.CacheFolder, region), field, pair => Atlas(FieldPreparation.FolderOf(_mod.CacheFolder, region), region, pair), _models) { Signature = signature };
        string pair = field.Meta.Primary;
        byte[] tiles = _tiles;
        if (tiles.Length > 0 && map.Loaded(pair) is { } loaded && LiveArt.Alike(loaded, tiles))
        {
            map.Repaint(pair, region.Frlg ? 640 : 512, tiles, loaded);
            map.Painted = tiles;
        }

        return map;
    }

    private Task<FieldMap> Load(string key) => _loaded.GetOrAdd(key, name => Task.Run(() =>
    {
        var (region, entry) = _maps[name];
        string folder = FieldPreparation.FolderOf(_mod.CacheFolder, region);

        try
        {
            var map = new FieldMap(folder, FileOf(folder, entry.File), pair => Atlas(folder, region, pair), _models);
            return map;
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
        string own = $"{map}@{(int)_view + 1}";
        return _view != FieldView.Perspective && File.Exists(Path.Combine(folder, own + ".field")) ? own : map;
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

        var (dusk, shade) = _day.At(_hour, time);
        var frame = new FieldFrame(camera.X * 16 - viewWidth / 2f, camera.Y * 16 - viewHeight / 2f, viewWidth, viewHeight, width, height, time, ActorPoses.From(sample.Actors, Door(map), _objects.GetValueOrDefault(_maps[key].Region.Id, Objects.None)))
        {
            Player = player is { Visible: true } ? ActorPoses.Place(player) : null,
            FlashRadius = _shownSight,
            FlashAtPlayer = !_maps[key].Region.Frlg,
            View = _view,
            Healing = _healing,
            Mosaic = leaving ? 0 : _pulse,
            Dusk = dusk,
            Shade = shade,
        };
        if (_floor is { } floor)
        {
            map.Recolour(PyramidFloor.Bank, floor);
        }

        Animate(map, _maps[key].Region);
        Fall(scale, viewWidth, viewHeight);
        RenderingServer.CallOnRenderThread(Callable.From(() => Draw(map, coming, frame)));
    }

    private void Fall(float scale, int width, int height)
    {
        var sky = _sky;
        if (_overlay is null || _falling is null || _screen is null)
        {
            return;
        }

        if (!ReferenceEquals(sky, _shownSky))
        {
            _shownSky = sky;
            _screen.SelfModulate = new Color(sky.Light, sky.Light, sky.Light);
            _overlay.Visible = sky.Pixels is not null;
            if (sky.Pixels is not null)
            {
                using var pixels = Image.CreateFromData(SkyWeather.Width, SkyWeather.Height, false, Image.Format.Rgba8, sky.Pixels);
                _falling.Update(pixels);
            }
        }

        // The game's own screen is in the middle of the view
        int left = Repeat(width - SkyWeather.Width, SkyWeather.Width), top = Repeat(height - SkyWeather.Height, SkyWeather.Height);
        _overlay.Position = new Vector2(left, top) * scale;
        _overlay.Size = new Vector2(width - left, height - top);
        _overlay.Scale = new Vector2(scale, scale);
    }

    private static int Repeat(int spare, int size) => spare <= 0 ? spare / 2 : spare / 2 % size - size;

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
    public void Watch(MapWatch blocks, DoorWatch doors, GameClock clock, SkyWeather weather, CaveLight cave, PyramidFloor pyramid, HealMachine machine, PoisonPulse poison)
    {
        _changes.Watch(blocks.Read());
        _sky = weather.Read();
        _healing = machine.Read();
        _pulse = poison.Read();
        _sight = cave.Read();
        _floor = pyramid.Read();
        _hour = _alwaysDay ? -1 : clock.Read();
        _door = doors.Read();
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
            _animating = Task.Run(() => map.Repaint(pair, region.Frlg ? 640 : 512, tiles, before));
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
                gone.ContinueWith(t => RenderingServer.CallOnRenderThread(Callable.From(() => Drop(t.Result))), TaskContinuationOptions.OnlyOnRanToCompletion);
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
        if (_failed || _picture is null)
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
            }

            var picture = _renderer.Draw(map, frame);
            if (picture.Texture != _shown)
            {
                _picture.TextureRdRid = _shown = picture.Texture;
            }
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            // From the next frame on, the host shows the game's own picture
            _failed = true;
            _mod.Log.Error($"The 3D field stopped, and the game shows in 2D: {error}");
        }
    }

    /// <summary>Gives everything back to the graphics card as the game closes, and draws no more.</summary>
    public void Close()
    {
        _failed = true;
        Detach();
    }

    public void Detach() => RenderingServer.CallOnRenderThread(Callable.From(() =>
    {
        if (_picture is not null)
        {
            _picture.TextureRdRid = default;
        }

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

/// <summary>The host's characters as the renderer takes them.</summary>
internal static class ActorPoses
{
    // The Pokémon the player surfs on, and the marks over someone's head
    private const string Effect = "game:effect/", Mount = Effect + "updatesurfblobfieldeffect", Emote = Effect + "spritecb_trainericons";

    /// <summary>The top left of the cell a character stands on, in map pixels, without the game's jumps and shakes.</summary>
    public static (float X, float Y) Place(SceneActor actor) => ((actor.X - actor.Shift - .5f) * 16, (actor.Y + actor.Lift - .5f) * 16);

    public static List<Pose> From(IReadOnlyList<SceneActor> actors, Pose? door, Objects objects)
    {
        var poses = new List<Pose>();
        if (door is not null)
        {
            poses.Add(door);
        }

        var rider = actors.FirstOrDefault(a => a.Role == ActorRole.Player && a.Visible);
        var mount = rider is null ? null : actors.FirstOrDefault(a => a.Visible && a.Picture is not null && a.Id.ToString() == Mount);
        bool surfing = mount is not null;
        if (mount is not null && rider is not null)
        {
            // It floats under its rider's cell, and only bobs by itself
            var (x, y) = Place(rider);
            poses.Add(Make(mount, PoseKind.Mount) with { X = x, Y = y });
        }

        foreach (var actor in actors.Where(a => a.Visible && a.Picture is not null))
        {
            if (actor.Role != ActorRole.Effect)
            {
                bool player = actor.Role == ActorRole.Player;
                var pose = Make(actor, PoseKind.Character) with { Player = player, Mounted = player && surfing };
                poses.Add(player ? pose : AsObject(pose, objects));
            }
            else if (actor.Id.ToString() == Emote)
            {
                // The game centres it 32 pixels above the feet of whoever it belongs to
                var emote = Make(actor, PoseKind.Emote);
                poses.Add(emote with { Y = emote.Y + 32 });
            }
            else if (KindOf(actor) is { } kind)
            {
                // A puff goes with whoever makes it, its foot at theirs; the rest belong to the cell their middle is in
                var effect = Make(actor, kind);
                float middle = effect.X + 8, across = effect.Y + 16 - actor.Picture!.Height / 2f;
                if (kind == PoseKind.Gate)
                {
                    poses.Add(effect with { X = middle, Y = across, OffsetX = 0, OffsetY = 0 });
                    continue;
                }

                poses.Add(kind == PoseKind.Puff
                    ? effect with { X = actor.X * 16 - 8, Y = actor.Y * 16 - 16, OffsetX = 0, OffsetY = 0 }
                    : effect with { X = MathF.Floor(middle / 16) * 16, Y = MathF.Floor(across / 16) * 16, OffsetX = 0, OffsetY = 0 });
            }
        }

        return poses;
    }

    // Grass and shadows aren't here: Papermon bends its own grass, and its sun casts the shadows
    private static PoseKind? KindOf(SceneActor actor) => actor.Id.ToString()[Effect.Length..] switch
    {
        "updatefootprintstiretracksfieldeffect" => PoseKind.Track,
        "waitfieldeffectspriteanim" => PoseKind.Ripple,
        "spritecallback_rotatinggate" => PoseKind.Gate,
        "updatehotspringswaterfieldeffect" => PoseKind.Ring,
        "updatesplashfieldeffect" or "updatefeetinflowingwaterfieldeffect" or "updatejumpimpacteffect" or "updatesandpilefieldeffect" or "updatesparklefieldeffect"
            or "updatebubblesfieldeffect" or "updateashfieldeffect" => PoseKind.Puff,
        _ => null,
    };

    private static Pose AsObject(Pose pose, Objects objects)
    {
        string key = FieldObject.KeyOf(pose.Pixels);
        return objects.Solid.TryGetValue(key, out var thing)
            ? pose with { Solid = thing, Width = thing.Width, Height = thing.Height, Pixels = thing.Picture }
            : pose with { Lifeless = objects.Flat.Contains(key) };
    }

    private static Pose Make(SceneActor actor, PoseKind kind)
    {
        var picture = actor.Picture!;
        var (x, y) = Place(actor);
        return new Pose(picture.Width, picture.Height, picture.Rgba, x, y) { Kind = kind, OffsetX = actor.Shift * 16, OffsetY = -actor.Lift * 16 };
    }
}
