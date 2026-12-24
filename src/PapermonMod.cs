// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.CompilerServices;
using ADMG101.ModApi;
using ADMG101.ModApi.Godot;
using ADMG101.ModApi.Views;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>Provides the one-time setup, and the 3D field where there's a game window to show it.</summary>
public sealed class PapermonMod : IMod
{
    public void Load(Mod mod)
    {
        var game = ExpansionSdk.Attach(mod);
        var preparation = new FieldPreparation(mod, game);
        mod.Provide<IViewPreparation>(preparation);

        // Godot is there only in a player's game window, not in the launcher's setup or on a server
        if (AppDomain.CurrentDomain.GetAssemblies().Any(assembly => assembly.GetName().Name == "GodotSharp"))
        {
            Show(mod, game, preparation);
        }
    }

    // Apart, so that nothing else ever looks for Godot
    [MethodImpl(MethodImplOptions.NoInlining)]
    private static void Show(Mod mod, ExpansionGame game, FieldPreparation preparation)
    {
        var stop = new CancellationTokenSource();
        var builder = new LateBuilder(mod, stop.Token);
        var field = new FieldContent(mod, game, builder);
        preparation.Ready += field.Add;
        mod.Provide<IWorldContent>(field);
        var blocks = new MapWatch(game);
        var doors = new DoorWatch(game);
        var clock = new GameClock(game);
        var weather = new SkyWeather(game);
        var pyramid = new PyramidFloor(game);
        var cave = new CaveLight(game, pyramid);
        var machine = new HealMachine(game);
        var poison = new PoisonPulse(game);
        mod.FrameFinished += () => field.Watch(blocks, doors, clock, weather, cave, pyramid, machine, poison);
        mod.Quitting += () =>
        {
            stop.Cancel();
            preparation.WaitForEnd();
            field.Close();
            builder.Dispose();
        };
        mod.AllModsLoaded += () =>
        {
            field.Warm();
            preparation.StartIfNeeded(stop.Token);
        };
    }
}
