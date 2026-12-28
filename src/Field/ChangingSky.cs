// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>Carries the low view's sky from one weather to the next.</summary>
internal sealed class ChangingSky
{
    // How long most of a change takes, and after how long out of sight the sky is simply there, both in seconds
    private const float Pace = 1.1f, Away = .5f;
    private const float Gone = .01f;

    private Heavens _now = new();
    private double _last = double.NegativeInfinity;
    private float _drifted, _speed = 1;
    private float? _bolt;

    /// <summary>The sky at this moment, on its way to <paramref name="wanted"/>.</summary>
    /// <param name="wanted">What the weather looks like.</param>
    /// <param name="speed">How fast its clouds drift.</param>
    /// <param name="flash">How bright lightning is now.</param>
    /// <param name="hasBolt">Whether this lightning shows a bolt.</param>
    /// <param name="time">Seconds, on a clock that never goes back.</param>
    /// <param name="isStill">Whether the player asked for less motion: the clouds stand still, and there's no lightning.</param>
    public Heavens At(Heavens wanted, float speed, float flash, bool hasBolt, double time, bool isStill)
    {
        float passed = (float)Math.Clamp(time - _last, 0, Away), part = passed >= Away ? 1 : 1 - MathF.Exp(-passed / Pace * 2);
        _last = time;
        _speed += (speed - _speed) * part;
        _drifted = (_drifted + passed * _speed) % 7200;
        _now = Toward(_now, wanted, part);
        if (isStill || flash <= 0 || !hasBolt)
        {
            _bolt = null;
        }
        else
        {
            // Each bolt has a place and a shape of its own
            _bolt ??= .12f + .76f * (float)(time * 7.31 % 1);
        }

        return _now with { Drifted = isStill ? null : _drifted, Flash = isStill ? 0 : flash, Bolt = _bolt };
    }

    private static Heavens Toward(Heavens from, Heavens to, float part)
    {
        // Rain thins out before snow starts
        bool isOther = from.Falls != to.Falls && from.FallAmount > Gone && part < 1;
        var falls = isOther ? from : to;
        float amount = Mix(from.FallAmount, isOther ? 0 : to.FallAmount);
        // Only rain has two slants in the game, and only its shader lets them change without a jump
        float slant = from.Falls == Falling.Rain && to.Falls == Falling.Rain ? Mix(from.FallSlant, to.FallSlant) : falls.FallSlant;
        return new Heavens
        {
            Clouds = Mix(from.Clouds, to.Clouds), Darkness = Mix(from.Darkness, to.Darkness), Veil = Mix(from.Veil, to.Veil),
            // A sky with no colour of its own near the ground takes the other's at once: none of it shows yet
            Horizon = from.HorizonShare <= Gone ? to.Horizon : to.HorizonShare <= 0 ? from.Horizon : Blend(from.Horizon, to.Horizon),
            HorizonShare = Mix(from.HorizonShare, to.HorizonShare),
            Fade = Mix(from.Fade, to.Fade), FadeEnd = Mix(from.FadeEnd, to.FadeEnd), Mist = Mix(from.Mist, to.Mist),
            Overcast = Mix(from.Overcast, to.Overcast), Sun = Mix(from.Sun, to.Sun), Light = Blend(from.Light, to.Light),
            Falls = falls.Falls, FallSlant = slant, FallColour = falls.FallColour, FallAmount = amount,
        };

        float Mix(float a, float b) => MathF.Abs(b - a) < .0005f ? b : a + (b - a) * part;

        (float R, float G, float B) Blend((float R, float G, float B) a, (float R, float G, float B) b) => (Mix(a.R, b.R), Mix(a.G, b.G), Mix(a.B, b.B));
    }
}
