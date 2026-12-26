// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// Lets more plants move in Papermon's light.glsl. Kind 43 sways as far for its height as its tall grass does, but doesn't part round a
/// walker's feet. Kind 44 sways as its trees do, and kind 45 floats. All three are coloured and lit as plain solids, kind 0, where Papermon's
/// own swaying kinds change a plant's colours.
/// </summary>
internal static class Breeze
{
    public static string Into(string light) => Lava.Change(
        light,
        ("    if (upright) surface.w=0.;", "    if (upright || (Surface.w>=43. && Surface.w<=45.)) surface.w=0.;"),
        ("Surface.w==11.0 || Surface.w==12.0) {", "Surface.w==11.0 || Surface.w==12.0 || Surface.w==43. || Surface.w==44.) {"),
        ("(Surface.w==3.0 ? aboveRoot*.085 : Surface.w>=11.0 ?", "(Surface.w==3.0 || Surface.w==43. ? aboveRoot*.085 : Surface.w>=11.0 && Surface.w!=44. ?"),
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
