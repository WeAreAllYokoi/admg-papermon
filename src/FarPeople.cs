// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>Who the game doesn't show, on the map they're on.</summary>
/// <param name="Key">The map, by the name the game window knows it by.</param>
/// <param name="Waiting">Those it hasn't loaded, where they'll stand.</param>
/// <param name="Hidden">Those it has loaded and hides because they're off its own screen, by how far they are from the player.</param>
internal sealed record FarView(string Key, Pose[] Waiting, Pose[] Hidden)
{
    public static readonly FarView None = new("", [], []);
}

/// <summary>
/// The people, Pokémon and things on the map that the game doesn't show, because they're off its own screen. The low view sees much further.
/// The game only loads those near its screen (TrySpawnObjectEvents, src/event_object_movement.c). The others stand where it will put them, as
/// it will show them first, so nothing moves when it does. Those it has loaded and hides are where the game has them.
/// </summary>
internal sealed class FarPeople(ExpansionGame game)
{
    // How far the game loads them, in cells from the player
    private const int LoadedLeft = 9, LoadedRight = 10, LoadedAbove = 7, LoadedBelow = 9;

    // How far they're drawn
    private const int Across = 22, Ahead = 28, Behind = 12;
    private const int Most = 64, FramesBetween = 8;
    private const uint Mon = 1 << 14, Shiny = 1 << 13, Female = 1 << 12, MostSpecies = 4000;

    // MOVEMENT_TYPE_BERRY_TREE_GROWTH, _TREE_DISGUISE, _MOUNTAIN_DISGUISE, _BURIED and _INVISIBLE (include/constants/event_object_movement.h):
    // they look different from their picture, or like nothing at all
    private static readonly HashSet<int> Unlike = [0x0C, 0x39, 0x3A, 0x3F, 0x4C];
    private readonly Dictionary<(uint Graphics, int Animation, int Step), Pose?> _pictures = [];
    private Dictionary<uint, ushort[]>? _palettes;
    private Pose[] _waiting = [];
    private int _wait, _x, _y;
    private long _kinds = -1;
    private uint _map;

    /// <summary>Who the game doesn't show now. Game thread, once a frame.</summary>
    /// <param name="key">The map they're on, by the name the game window knows it by.</param>
    public FarView Read(string key)
    {
        if (!game.Symbols.TryGetAddress("gSaveBlock1Ptr", out uint pointer) || Guest.Memory.Read32(pointer) is not (> 0 and var save))
        {
            return FarView.None;
        }

        var saved = new SaveBlock1View(save);
        var place = saved.Pos;
        uint map = game.Location.Map.Value;
        if (--_wait <= 0 || place.X != _x || place.Y != _y || map != _map)
        {
            (_wait, _x, _y, _map) = (FramesBetween, place.X, place.Y, map);
            _waiting = [.. Waiting(saved, map)];
        }

        return new FarView(key, _waiting, [.. Hidden()]);
    }

    // The game goes on moving them, so they're where their sprites are and in the same step
    private IEnumerable<Pose> Hidden()
    {
        if (!game.Symbols.TryGetAddress("gSprites", out uint sprites) || !game.ObjectEvents.Any(p => p.IsActive && p.IsPlayer))
        {
            yield break;
        }

        var (left, top) = Feet(sprites, game.ObjectEvents.First(p => p.IsActive && p.IsPlayer).SpriteId);
        foreach (var person in game.ObjectEvents)
        {
            if (!person.IsActive || person.IsPlayer || person.IsInvisible || person.View.OffScreen == 0 || Unlike.Contains(person.MovementType))
            {
                continue;
            }

            var sprite = new SpriteView(SpriteView.ElementAt(sprites, person.SpriteId).Address);
            if (sprite.InUse != 0 && Picture((uint)person.GraphicsId, sprite.AnimNum, sprite.AnimCmdIndex) is { } pose)
            {
                var (x, y) = Feet(sprites, person.SpriteId);
                yield return pose with { X = x - left, Y = y - top, Under = IsUnder(person.Elevation) };
            }
        }
    }

    // A person's sprite is centred on its cell from side to side and stands on it, whatever its size
    private static (int X, int Y) Feet(uint sprites, int id)
    {
        var sprite = new SpriteView(SpriteView.ElementAt(sprites, id).Address);
        return (sprite.X, sprite.Y - sprite.CenterToCornerVecY);
    }

    private static bool IsUnder(int elevation) => elevation is not (4 or 6 or 8 or 10 or >= 12);

    private IEnumerable<Pose> Waiting(SaveBlock1View saved, uint map)
    {
        if (!game.Symbols.TryGetAddress("gMapHeader", out uint header) || new MapHeaderView(header).Events is not (> 0 and var events)
            || !game.Symbols.TryGetAddress("gInitialMovementTypeFacingDirections", out uint facings))
        {
            yield break;
        }

        var loaded = Loaded(map);
        int count = Math.Min((int)new MapEventsView(events).ObjectEventCount, Most);
        for (int i = 0; i < count; i++)
        {
            var person = saved.ObjectEventTemplates(i);
            int x = person.X - _x, y = person.Y - _y, movement = person.MovementType;
            bool isNear = x is >= -LoadedLeft and <= LoadedRight && y is >= -LoadedAbove and <= LoadedBelow;
            if (isNear || Math.Abs(x) > Across || y is < -Ahead or > Behind || person.Kind != 0 || Unlike.Contains(movement)
                || loaded.Contains(person.LocalId) || IsHidden(person.FlagId))
            {
                continue;
            }

            // The game counts south, north, west and east from 1, and its pictures from 0 in the same order
            int facing = Math.Clamp(Guest.Memory.Read8(facings + (uint)movement) - 1, 0, 3);
            if (Picture(person.GraphicsId, facing, 0) is { } pose)
            {
                yield return pose with { X = person.X * 16, Y = person.Y * 16, Under = IsUnder(person.Elevation) };
            }
        }
    }

    private HashSet<int> Loaded(uint map)
    {
        var found = new HashSet<int>();
        foreach (var person in game.ObjectEvents)
        {
            if (person.View.Active != 0 && person.View.MapId == map)
            {
                found.Add(person.LocalId);
            }
        }

        return found;
    }

    private bool IsHidden(uint flag)
    {
        if (flag == 0)
        {
            return false;
        }

        if (game.Flags.IsSaved(flag))
        {
            return !game.Flags.TryReadSaved(flag, out bool isSet) || isSet;
        }

        // Kanto's own flags lie outside the save block (ADMG_GetRegionalFlagPointer, src/admg_state.c). Any other kind can't be read here, so
        // those people come when the game loads them.
        return game.Flags.Rules.RegionOf(flag) is not { Kind: "kantoNative" } own || !game.Symbols.TryGetAddress("gADMG_KantoFlags", out uint bits)
            || (Guest.Memory.Read8(bits + (flag - own.First) / 8) >> (int)((flag - own.First) % 8) & 1) != 0;
    }

    // Null for graphics that mods add and those a script picks: they come when the game loads them
    private Pose? Picture(uint graphics, int animation, int step)
    {
        if (_pictures.TryGetValue((graphics, animation, step), out var known))
        {
            return known;
        }

        Pose? pose = null;
        _palettes ??= ObjectPictures.Palettes(game);
        if ((graphics & Mon) != 0)
        {
            pose = Pokemon(graphics, animation, step);
        }
        else if (game.Symbols.TryGetAddress("gObjectEventGraphicsInfoPointers", out uint table) && graphics < Kinds()
            && Guest.Memory.Read32(table + graphics * 4) is not 0 and var info)
        {
            // A light's place on the map isn't someone: the game puts a glow there instead (SpawnLightSprite)
            bool isLight = game.Symbols.TryGetAddress("gObjectEventGraphicsInfo_BallLight", out uint light) && info == light;
            pose = isLight ? null : Made(ObjectPictures.Posed(new ObjectEventGraphicsInfoView(info), _palettes, animation, step));
        }

        return _pictures[(graphics, animation, step)] = pose;
    }

    // OBJ_EVENT_MON and the bits beside it (include/constants/event_objects.h): the rest is the species
    private Pose? Pokemon(uint graphics, int animation, int step)
    {
        uint species = graphics & ~(7u << 12);
        if (!game.Symbols.TryGetAddress("gSpeciesInfo", out uint table) || species == 0 || species > MostSpecies || _palettes is null)
        {
            return null;
        }

        var info = new SpeciesInfoView(SpeciesInfoView.ElementAt(table, (int)species).Address);
        bool isFemale = (graphics & Female) != 0 && info.OverworldDataFemale.Images != 0, isShiny = (graphics & Shiny) != 0;
        uint palette = isFemale ? (isShiny ? info.OverworldShinyPaletteFemale : info.OverworldPaletteFemale) : isShiny ? info.OverworldShinyPalette : info.OverworldPalette;
        return Made(ObjectPictures.Posed(isFemale ? info.OverworldDataFemale : info.OverworldData, _palettes, animation, step, palette));
    }

    private static Pose? Made((byte[] Pixels, int Width, int Height)? picture) =>
        picture is var (pixels, width, height) ? new Pose(width, height, pixels, 0, 0) : null;

    // How many graphics the game's table has. It has gaps, and other tables come right after it.
    private long Kinds()
    {
        if (_kinds < 0)
        {
            _kinds = game.Layout.Constants.GetValueOrDefault("NUM_OBJ_EVENT_GFX");
        }

        return _kinds;
    }
}
