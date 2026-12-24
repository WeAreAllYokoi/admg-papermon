// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
// The looks, their hours and how they change are Papermon's timeofday.lua.

namespace PapermonField;

/// <summary>Papermon's outdoor light by the hour.</summary>
internal sealed class DayLight
{
    private readonly record struct Look(float Dusk, float R, float G, float B)
    {
        public Look To(Look other, float part) => new(Dusk + (other.Dusk - Dusk) * part, R + (other.R - R) * part, G + (other.G - G) * part, B + (other.B - B) * part);

        public float From(Look other) => MathF.Abs(Dusk - other.Dusk) + MathF.Abs(R - other.R) + MathF.Abs(G - other.G) + MathF.Abs(B - other.B);
    }

    private static readonly Look Day = new(0, 1, 1, 1), Dawn = new(.55f, .94f, .94f, .84f), Golden = new(.45f, .95f, 1, .88f),
        Dusk = new(1, .9f, .93f, .81f), Violet = new(.8f, .62f, .73f, .93f), Night = new(.55f, .39f, .57f, .86f);

    // From 6:00, with the hours past midnight counted on
    private static readonly (float Hour, Look Look)[] Dial =
    [
        (6, Dawn), (7.5f, Day), (15, Day), (16.5f, Golden), (18, Dusk), (18.75f, Violet), (19.5f, Night), (28.5f, Night), (29.25f, Violet), (30, Dawn),
    ];

    private Look _now = Day;
    private double _last = -1;

    /// <summary>The light at an hour, easing over a second from what it was. An hour below 0 is always day.</summary>
    public (float Dusk, (float R, float G, float B) Shade) At(float hour, double time)
    {
        var wanted = hour < 0 ? Day : Of(hour);
        float part = _last < 0 ? 1 : (float)Math.Min(1, (time - _last) * 5);
        _last = time;
        _now = _now.From(wanted) < .005f ? wanted : _now.To(wanted, part);
        return (_now.Dusk, (1 - _now.R, 1 - _now.G, 1 - _now.B));
    }

    private static Look Of(float hour)
    {
        float h = hour < 6 ? hour + 24 : hour;
        for (int i = 0; i + 1 < Dial.Length; i++)
        {
            var (from, a) = Dial[i];
            var (to, b) = Dial[i + 1];
            if (h < to)
            {
                return a.To(b, (h - from) / (to - from));
            }
        }

        return Dawn;
    }
}
