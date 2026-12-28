// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>Everything the field reads from the running game each frame.</summary>
internal sealed class FieldWatch
{
    private readonly ExpansionGame _game;

    public FieldWatch(ExpansionGame game)
    {
        _game = game;
        Pyramid = new PyramidFloor(game);
        (Blocks, Doors, Clock) = (new MapWatch(game), new DoorWatch(game), new GameClock(game));
        (Weather, Cave) = (new SkyWeather(game), new CaveLight(game, Pyramid));
        Far = new FarPeople(game);
        (Machine, Poison) = (new HealMachine(game), new PoisonPulse(game));
    }

    public MapWatch Blocks { get; }

    public DoorWatch Doors { get; }

    public GameClock Clock { get; }

    public SkyWeather Weather { get; }

    public CaveLight Cave { get; }

    public PyramidFloor Pyramid { get; }

    public FarPeople Far { get; }

    public HealMachine Machine { get; }

    public PoisonPulse Poison { get; }

    /// <summary>The number of the sprite that is the arrow at an exit, or -1 when there's no player.</summary>
    public int Arrow()
    {
        foreach (var person in _game.ObjectEvents)
        {
            if (person.IsActive && person.IsPlayer)
            {
                return person.View.WarpArrowSpriteId;
            }
        }

        return -1;
    }
}
