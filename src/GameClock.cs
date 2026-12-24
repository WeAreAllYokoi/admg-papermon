// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi.Guest;
using EmeraldExpansion.Sdk;
using EmeraldExpansion.Sdk.Data;

namespace PapermonField;

/// <summary>
/// The hour the game colours its own maps by. Papermon has no clock and asks another mod for the hour; here Expansion's day and
/// night answers, and with that option off it's always day, as in Papermon by itself.
/// </summary>
internal sealed class GameClock
{
    private readonly uint _time, _override;
    private bool _changes;

    public GameClock(ExpansionGame game)
    {
        if (game.Symbols.TryGetAddress("gLocalTime", out _time))
        {
            game.Symbols.TryGetAddress("sHoursOverride", out _override);

            // The game asks this as it loads each map, and it's true outdoors with its day and night on
            game.Functions.HookReturn("MapHasNaturalLight", context => _changes = context.Result != 0);
        }
    }

    /// <summary>The hour from 0 to 24, with minutes as its fraction, or below 0 when the light doesn't change. Game thread.</summary>
    public float Read()
    {
        if (!_changes)
        {
            return -1;
        }

        int over = _override == 0 ? 0 : Guest.Memory.Read8(_override);
        var time = new TimeView(_time);
        return over != 0 ? over : time.Hours + time.Minutes / 60f;
    }
}
