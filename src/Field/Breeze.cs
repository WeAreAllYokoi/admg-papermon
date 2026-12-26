// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// Lets more plants move in Papermon's light.glsl, and makes its trees calmer: they stand still, and a breeze passes
/// through every 12 seconds. It moves them about twice as far as their own sway did. Kind 43 sways as far for its
/// height as Papermon's tall grass does, but doesn't part round a walker's feet, and kind 45 floats. Kind 44 is a
/// tree's crown, and moves as Papermon's leaves do, kind 1. These three are coloured and lit as plain solids, kind 0,
/// as the colours of Papermon's own swaying kinds would change a plant's. Kind 46 is what hangs in a tree: it moves
/// with the leaves and has only its own colours, as kind -1.
/// </summary>
internal static class Breeze
{
    public static string Into(string light) => Lava.Change(
        light,
        ("    if (upright) surface.w=0.;", """
                if (upright || (Surface.w>=43. && Surface.w<=45.)) surface.w=0.;
                if (Surface.w==46.) surface.w=-1.;
            """),
        (
            "Surface.w==11.0 || Surface.w==12.0) {",
            "Surface.w==11.0 || Surface.w==12.0 || Surface.w==43. || Surface.w==44. || Surface.w==46.) {"),
        (
            "(Surface.w==3.0 ? aboveRoot*.085 : Surface.w>=11.0 ?",
            "(Surface.w==3.0 || Surface.w==43. ? aboveRoot*.085 : Surface.w==11. || Surface.w==12. ?"),
        (
            "max(0.,aboveRoot-.8)*.010);",
            "max(0.,aboveRoot-.5)*.020*smoothstep(.35,1.,sin(moment*.52359877560-root.x*.12-root.y*.05)));"),
        ("    worldPos=p;\n", """
                if (Surface.w==45.) {
                    // Everything in one lily's picture drifts, rises and rocks together. Every rate divides the clock's 7200 seconds evenly.
                    highp vec2 from=planted+worldOffset;
                    highp vec3 wave=6.28318530718*moment/vec3(5.,6.,8.)+vec3(dot(from,vec2(1.3,.7)),dot(from,vec2(.6,1.9)),dot(from,vec2(1.7,1.1)));
                    vec2 rock=vec2(sin(wave.y),cos(wave.z))*.045;
                    vec2 away=p.xz-planted;
                    p.xz+=vec2(sin(wave.z),.6*cos(wave.y))*.05+rock*aboveRoot;
                    p.y+=.022+.012*sin(wave.x)-.3*dot(rock,away);
                }
                worldPos=p;

            """));
}
