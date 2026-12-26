// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// Lets a few leaves or petals fall in Papermon's light.glsl: petals are kind 47, autumn leaves kind 48. They come off a tree
/// while the breeze passes through it, and drift with it to the ground. About half of them fall each time, picked anew.
/// They cast no shadow and have no reflection.
/// </summary>
internal static class Petals
{
    public static string Into(string light) => Lava.Change(
        light,
        ("extern vec4 modelPosition;", "extern vec4 modelPosition;\nextern bool petals;\nextern bool leaves;"),
        ("    if (Surface.w==3.0 || Surface.w==1.0 ||", """
                if (Surface.w==47. || Surface.w==48.) {
                    highp vec2 tree=planted+worldOffset;
                    highp float wind=(moment*.52359877560-tree.x*.12-tree.y*.05)/6.28318530718;
                    highp vec3 leaf=vec3(vertex.x*7.+tree.x,vertex.y*5.+floor(wind),vertex.z*7.+tree.y);
                    highp float one=fract(sin(dot(leaf,vec3(12.9898,78.233,37.719)))*43758.5453);
                    highp float two=fract(one*61.7);
                    float fall=(fract(wind)-.08-.24*two)/.38;
            #if defined(SUN_PASS) || defined(MIRROR_PASS)
                    fall=-1.;
            #endif
                    if (!(Surface.w==47. ? petals : leaves) || one>.5 || fall<=0. || fall>=1.) return vec4(2.,2.,2.,1.);
                    p+=vec3(1.1*fall+.13*sin(fall*8.+two*6.28),.04*fall-aboveRoot*fall,.08+.75*fall+.1*cos(fall*7.+two*9.));
                    vec2 corner=sign(Surface.xy)*.08*smoothstep(0.,.05,fall)*(1.-smoothstep(.93,1.,fall));
                    float spin=fall*9.+two*6.28, tilt=fall*6.+one*12.;
                    p+=vec3(cos(spin),0.,sin(spin))*corner.x+vec3(0.,cos(tilt),sin(tilt))*corner.y;
                    surface=vec4(0.,1.,0.,0.);
                }
                if (Surface.w==3.0 || Surface.w==1.0 ||
            """));
}
