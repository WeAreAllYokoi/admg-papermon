// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Globalization;
using System.Numerics;
using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;
using EmeraldExpansion.Sdk.Maps;
using EmeraldExpansion.Sdk.Scripts;

namespace PapermonField;


/// <summary>
/// Finds the blocks a map's own scripts change (<c>setmetatile</c>), by following every script the map can start. A game built on
/// Emerald Expansion keeps its scripts the same way, so its doors and switches are found too. A script it can't follow, because of a
/// command it doesn't know, is left there. Read it on the game's thread; it runs no game code.
/// </summary>
internal sealed class ScriptBlocks
{
    // The map script tables whose entries wait for a variable: ON_FRAME_TABLE and ON_WARP_INTO_MAP_TABLE
    private const int FrameTable = 2, WarpTable = 4, MostCommands = 4000, MostScripts = 20000, FirstVar = 0x4000;

    // What a script adds to the address of a function that asks for effects (ROM_SIZE, constants/gba_constants.inc), and the options of
    // givemon and createmon that have a value after them
    private const uint AsksForEffects = 0x02000000, MonValues = 0x03FFFFFF;
    private readonly Dictionary<byte, (string Name, int Length)> _commands = [];
    private readonly Dictionary<uint, int> _natives = [];
    private readonly uint _createMon;

    // Puts rock or water back where a cave was, after Groudon's or Kyogre's weather. Each route with such a cave reaches it, and it has
    // the squares of all of them.
    private readonly uint _cleanup;

    public ScriptBlocks(ExpansionGame game)
    {
        var encoding = ScriptEncoding.For(game.Layout);
        foreach (var (name, length) in ScriptLengths.Commands.Append(new("DYNMULTICHOICE", 0)))
        {
            try
            {
                _commands[encoding.Opcode(name)] = (name, length);
            }
            catch (NotSupportedException)
            {
                // This build has no such command
            }
        }

        foreach (var (name, length) in ScriptLengths.Natives)
        {
            if (game.Symbols.TryGetAddress(name, out uint at))
            {
                _natives[at & ~1u] = length;
            }
        }

        _createMon = game.Symbols.TryGetAddress("ScrCmd_createmon", out uint create) ? create & ~1u : 0;
        _cleanup = game.Symbols.TryGetAddress("AbnormalWeather_EventScript_CleanupMapTiles", out uint cleanup) ? cleanup : 0;
    }

    /// <summary>Each run of blocks the map's scripts set together, and the other layouts they give the map (<c>setmaplayoutindex</c>).</summary>
    public (List<BlockChange[]> Runs, HashSet<uint> Layouts) Read(GameMap map)
    {
        var starts = new Queue<(uint At, Known Known)>(Starts(map).Select(at => (at, Known.Nothing)));
        var seen = new HashSet<(uint, string)>();
        var found = new List<BlockChange[]>();
        var layouts = new HashSet<uint>();
        while (starts.TryDequeue(out var start))
        {
            if (IsRom(start.At) && start.At != _cleanup && seen.Count < MostScripts && seen.Add((start.At, start.Known.ToString())))
            {
                Follow(start.At, start.Known, map, starts, found, layouts);
            }
        }

        return (found, layouts);
    }

    // Far more than any map has, for data that isn't a table
    private const uint MostRows = 256;

    private static bool IsRom(uint address) => address is >= 0x08000000 and < 0x0E000000;

    private static IEnumerable<uint> Starts(GameMap map)
    {
        for (uint at = map.Scripts; at < map.Scripts + MostRows * 5 && IsRom(at) && Guest.Memory.Read8(at) is > 0 and var kind; at += 5)
        {
            uint script = Word(at + 1);
            if (kind is not (FrameTable or WarpTable))
            {
                yield return script;
                continue;
            }

            for (uint row = script; row < script + MostRows * 8 && IsRom(row) && Guest.Memory.Read16(row) != 0; row += 8)
            {
                yield return Word(row + 4);
            }
        }

        if (map.Events == 0)
        {
            yield break;
        }

        var events = new MapEventsView(map.Events);
        for (int i = 0; i < events.ObjectEventCount; i++)
        {
            yield return ObjectEventTemplateView.ElementAt(events.ObjectEvents, i).Script;
        }

        for (int i = 0; i < events.CoordEventCount; i++)
        {
            yield return CoordEventView.ElementAt(events.CoordEvents, i).Script;
        }

        for (int i = 0; i < events.BgEventCount; i++)
        {
            // Those of other kinds hold an item or a secret base here, which isn't an address
            yield return BgEventView.ElementAt(events.BgEvents, i).BgUnionScript;
        }
    }

    private void Follow(uint at, Known known, GameMap map, Queue<(uint, Known)> starts, List<BlockChange[]> found, HashSet<uint> layouts)
    {
        var run = new List<BlockChange>();
        for (int n = 0; n < MostCommands && IsRom(at) && _commands.TryGetValue(Guest.Memory.Read8(at), out var command); n++)
        {
            uint next = at + 1 + (uint)command.Length;
            switch (command.Name)
            {
                case "SETMETATILE":
                    int x = Half(at + 1), y = Half(at + 3), block = Half(at + 5), solid = Half(at + 7);
                    // A place or a block kept in a variable isn't known until the script runs
                    if (x < map.Width && y < map.Height && block < 1024 && solid < FirstVar)
                    {
                        run.RemoveAll(c => c.X == x && c.Y == y);
                        run.Add(new BlockChange(x, y, (ushort)block, solid != 0));
                    }

                    break;
                case "SETMAPLAYOUTINDEX":
                    layouts.Add(command.Length == 2 ? (uint)Half(at + 1) : Word(at + 1));
                    break;
                case "SETVAR":
                    known = known.With(Half(at + 1), Half(at + 3));
                    break;
                case "COPYVAR" or "SETORCOPYVAR":
                    known = known.With(Half(at + 1), Half(at + 3) is var from && from < FirstVar && command.Name == "SETORCOPYVAR" ? from : known.Of(from));
                    break;
                case "COMPARE_VAR_TO_VALUE":
                    known = known with { Compared = known.Of(Half(at + 1)) is { } value ? value.CompareTo(Half(at + 3)) : null };
                    break;
                case "ADDVAR" or "SUBVAR":
                    known = known.With(Half(at + 1), null);
                    break;
                case "SPECIALVAR":
                    known = Known.Nothing;
                    break;
                case "GETPLAYERXY":
                    known = known.With(Half(at + 1), null).With(Half(at + 3), null);
                    break;
                case var name when name.StartsWith("COMPARE", StringComparison.Ordinal) || name.StartsWith("CHECK", StringComparison.Ordinal):
                    known = known with { Compared = null };
                    break;
                case "GOTO_IF" or "CALL_IF":
                    bool? taken = known.Takes(Guest.Memory.Read8(at + 1));
                    if (taken != false)
                    {
                        starts.Enqueue((Word(at + 2), known));
                    }

                    if (command.Name == "CALL_IF")
                    {
                        known = taken == false || !Sets(Word(at + 2)) ? known : Known.Nothing;
                    }
                    else if (taken == true)
                    {
                        Keep();
                        return;
                    }

                    break;
                case "CALL":
                    starts.Enqueue((Word(at + 1), known));
                    known = Sets(Word(at + 1)) ? Known.Nothing : known;
                    break;
                case "GOTO":
                    starts.Enqueue((Word(at + 1), known));
                    Keep();
                    return;
                case "END" or "RETURN":
                    Keep();
                    return;
                case "DELAY" or "WAITSTATE" or "SPECIAL":
                    // The blocks so far are seen before the next ones come. The game's code can set any variable.
                    Keep();
                    known = command.Name == "SPECIAL" ? Known.Nothing : known;
                    break;
                case "TRAINERBATTLE":
                    // Both trainers' scripts for after the battle
                    starts.Enqueue((Word(at + 15), Known.Nothing));
                    starts.Enqueue((Word(at + 32), Known.Nothing));
                    known = Known.Nothing;
                    break;
                case "DYNMULTICHOICE":
                    next = at + 12 + (uint)Guest.Memory.Read8(at + 11) * 4;
                    break;
                case "CALLNATIVE":
                    known = Known.Nothing;
                    uint native = Word(at + 1) & ~(AsksForEffects | 1u);
                    next += native == _createMon ? 10 + 2 * (uint)BitOperations.PopCount(Word(at + 11) & MonValues) : (uint)_natives.GetValueOrDefault(native);
                    break;
            }

            at = next;
        }

        Keep();

        void Keep()
        {
            if (run.Count > 0)
            {
                found.Add([.. run]);
                run.Clear();
            }
        }
    }

    // Whether a script that's called may leave other variables than it found. Only a plain one surely doesn't.
    private bool Sets(uint at)
    {
        for (int n = 0; n < MostCommands && IsRom(at) && _commands.TryGetValue(Guest.Memory.Read8(at), out var command); n++)
        {
            switch (command.Name)
            {
                case "RETURN" or "END":
                    return false;
                case "SETVAR" or "ADDVAR" or "SUBVAR" or "COPYVAR" or "SETORCOPYVAR" or "SPECIALVAR" or "SPECIAL" or "GETPLAYERXY" or "CALLNATIVE" or "GOTONATIVE"
                    or "GOTO" or "GOTO_IF" or "CALL" or "CALL_IF" or "TRAINERBATTLE" or "DYNMULTICHOICE":
                    return true;
            }

            at += 1 + (uint)command.Length;
        }

        return true;
    }

    /// <summary>The variables a script has just set, so that a script shared by many doors is followed only to the one it's for.</summary>
    private sealed record Known(string Values, int? Compared)
    {
        public static readonly Known Nothing = new("", null);

        // Only the ones that scripts hand each other: VAR_TEMP_0 to VAR_TEMP_F, and VAR_0x8000 to VAR_0x800B
        private static bool Kept(int variable) => variable is >= 0x4000 and <= 0x400F or >= 0x8000 and <= 0x800B;

        public int? Of(int variable) => Values.Split(';').FirstOrDefault(v => v.StartsWith($"{variable}=", StringComparison.Ordinal)) is { } known
            ? int.Parse(known.AsSpan(known.IndexOf('=') + 1), CultureInfo.InvariantCulture) : null;

        public Known With(int variable, int? value)
        {
            if (!Kept(variable))
            {
                return this;
            }

            var others = Values.Split(';', StringSplitOptions.RemoveEmptyEntries).Where(v => !v.StartsWith($"{variable}=", StringComparison.Ordinal));
            return this with { Values = string.Join(';', (value is null ? others : others.Append($"{variable}={value}")).Order(StringComparer.Ordinal)) };
        }

        /// <summary>Whether a jump on the last comparison is taken, when that's known.</summary>
        public bool? Takes(int condition) => Compared is not { } c ? null : condition switch
        {
            0 => c < 0, 1 => c == 0, 2 => c > 0, 3 => c <= 0, 4 => c >= 0, 5 => c != 0, _ => null,
        };
    }

    // Scripts aren't aligned
    private static int Half(uint at) => Guest.Memory.Read8(at) | Guest.Memory.Read8(at + 1) << 8;

    private static uint Word(uint at) => (uint)Half(at) | (uint)Half(at + 2) << 16;
}
