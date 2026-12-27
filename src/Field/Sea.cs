// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// Gives Johto's violet water the blue that the rest of its sea has. Papermon's light.glsl tints its water for that blue, FireRed's,
/// and on violet the shallows and the shore stand out as hard edges. Both seas have the same
/// waves in the same four shades. The pictures of rocks in the sea have some of the violet at their edges, so it changes there too.
/// </summary>
internal static class Sea
{
    public static string Into(string light) => Lava.Change(
        light,
        ("extern Image reflections;", "extern Image reflections;\nextern bool violetSea;"),
        ("#if !defined(SUN_PASS)\n    // Only the outward faces", """
            #if !defined(SUN_PASS) && !defined(MIRROR_PASS)
                if (violetSea && k!=4. && k!=26.) {
                    float red=px.r/max(px.b,.01), green=px.g/max(px.b,.01);
                    float violet=smoothstep(.34,.38,red)*(1.-smoothstep(.48,.54,red))*(1.-smoothstep(.58,.66,green))*smoothstep(.7,.78,px.b);
                    vec3 blue=vec3(.29*px.b*px.b,mix(.482,.58,clamp((green-.388)/.161,0.,1.))*px.b,.871*px.b);
                    px.rgb=mix(px.rgb,blue,violet);
                }
            #endif
            #if !defined(SUN_PASS)
                // Only the outward faces
            """));
}
