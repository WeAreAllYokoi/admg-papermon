// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using ADMG101.ModApi.Presentation;

namespace PapermonField;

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

        // The game keeps no level for an effect. Those near a bridge belong to the player
        bool under = rider is not null && IsUnder(rider);
        if (mount?.Picture is { } board && rider is not null)
        {
            // It floats under its rider's cell, and only bobs by itself
            var (x, y) = Place(rider);
            poses.Add(Make(mount, board, PoseKind.Mount) with { X = x, Y = y, Under = under });
        }

        foreach (var actor in actors)
        {
            if (actor is not { Visible: true, Picture: { } picture })
            {
                continue;
            }

            if (actor.Role != ActorRole.Effect)
            {
                bool player = actor.Role == ActorRole.Player;
                var pose = Make(actor, picture, PoseKind.Character) with { Player = player, Mounted = player && surfing };
                poses.Add(Grounded(player ? pose : AsObject(pose, objects)));
            }
            else if (actor.Id.ToString() == Emote)
            {
                // The game centres it 32 pixels above the feet of whoever it belongs to
                var emote = Make(actor, picture, PoseKind.Emote) with { Under = under };
                poses.Add(emote with { Y = emote.Y + 32 });
            }
            else if (KindOf(actor) is { } kind)
            {
                // A puff goes with whoever makes it, its foot at theirs; the rest belong to the cell their middle is in
                var effect = Make(actor, picture, kind) with { Under = under };
                float middle = effect.X + 8, across = effect.Y + 16 - picture.Height / 2f;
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

    /// <summary>
    /// Whether the game draws it behind the map's top layer, and so below any bridge it's at (sElevationToPriority,
    /// src/event_object_movement.c). The game goes by the level someone came from, which only differs on cells without a level of their own.
    /// </summary>
    public static bool IsUnder(SceneActor actor) => (int)actor.Height is not (4 or 6 or 8 or 10 or >= 12);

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

    // A sprite in the game's doubled box reaches below the ground with rows that are empty. Without them its picture ends at its feet, where its
    // shadow starts.
    private static Pose Grounded(Pose pose)
    {
        int below = Math.Min(Poses.FootGap(pose), (int)MathF.Round(pose.OffsetY));
        if (pose.Solid is not null || below <= 0)
        {
            return pose;
        }

        int height = pose.Height - below;
        return pose with { Height = height, Pixels = pose.Pixels[..(height * pose.Width * 4)], OffsetY = pose.OffsetY - below };
    }

    private static Pose Make(SceneActor actor, PresentationImage picture, PoseKind kind)
    {
        var (x, y) = Place(actor);
        return new Pose(picture.Width, picture.Height, picture.Rgba, x, y) { Kind = kind, OffsetX = actor.Shift * 16, OffsetY = -actor.Lift * 16, Under = IsUnder(actor) };
    }
}
