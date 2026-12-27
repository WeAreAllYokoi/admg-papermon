// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.CompilerServices;
using ADMG101.ModApi;
using ADMG101.ModApi.Godot;
using ADMG101.ModApi.Guest;
using ADMG101.ModApi.Views;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>Provides the one-time setup, and the 3D field where there's a game window to show it.</summary>
public sealed class PapermonMod : IMod
{
    public void Load(Mod mod)
    {
        var game = ExpansionSdk.Attach(mod);
        var changed = new ChangedMaps(mod, game);
        mod.AllModsLoaded += changed.Remember;
        var preparation = new FieldPreparation(mod, game, changed);
        mod.Provide<IViewPreparation>(preparation);

        // Godot is there only in a player's game window, not in the launcher's setup or on a server
        if (AppDomain.CurrentDomain.GetAssemblies().Any(assembly => assembly.GetName().Name == "GodotSharp"))
        {
            Show(mod, game, preparation, changed);
        }
    }

    // Apart, so that nothing else ever looks for Godot
    [MethodImpl(MethodImplOptions.NoInlining)]
    private static void Show(Mod mod, ExpansionGame game, FieldPreparation preparation, ChangedMaps changed)
    {
        var stop = new CancellationTokenSource();
        var builder = new LateBuilder(mod, changed, stop.Token);
        var field = new FieldContent(mod, game, builder, changed);
        preparation.Ready += field.Add;
        mod.Provide<IWorldContent>(field);
        var watch = new FieldWatch(game);
        mod.FrameFinished += () => field.Watch(watch);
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

            // The SDK makes the mods' changes to the maps in the same event, and asked for it before this
            Guest.Machine.Relocations.Freezing += () =>
            {
                field.Add(ReadyMap.Find(mod, game));
                preparation.StartIfNeeded(stop.Token);
            };
        };
    }
}
