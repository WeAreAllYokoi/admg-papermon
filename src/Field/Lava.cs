// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// Adds molten rock to Papermon's light.glsl, which has none: kind 41 lies level and kind 42 falls. Maps without them, as all of Kanto's,
/// Hoenn's and Johto's are, look the same with it.
/// </summary>
internal static class Lava
{
    // One plain square of the map's own lava art, at a fixed place on its sheet, creeps across a pool or runs down a fall. Its pixels stay on
    // the map's grid and melt from one shade into the next. The rim and the rock keep still.
    private const string Moving = """
        #if !defined(SUN_PASS) && !defined(MIRROR_PASS)
        const highp vec2 lavaAt=vec2(528.,32.);
        vec3 lavaTexel(Image tex,highp vec2 cell) {
            return Texel(tex,(lavaAt+mod(cell,16.)+.5)/sheetSize).rgb;
        }
        float lavaMask(vec3 ink) {
            return smoothstep(.49,.56,ink.r-ink.b);
        }
        vec3 lavaColor(Image tex,bool falls,out float heat) {
            // Every rate completes whole turns in 24 seconds, and 24 divides the clock's 7200.
            highp float t=mod(moment,24.)/24.;
            highp vec2 cell=floor((falls ? vec2(continuousXZ.x,tileUV.x) : continuousXZ)*16.);
            highp vec2 at=cell/16.;
            // Slow swirls: some of the crust runs ahead and some lags behind.
            highp vec2 drift=falls ? 16.*vec2(0.,9.*t) : 16.*vec2(-t,t);
            drift+=(falls ? 1.1 : 1.9)*vec2(sin(at.y*1.13+at.x*.41+turn*t),cos(at.x*.97-at.y*.53+turn*t));
            highp vec2 from=cell-drift;
            highp vec2 low=floor(from);
            vec2 part=smoothstep(.2,.8,from-low);
            vec3 ink=mix(mix(lavaTexel(tex,low),lavaTexel(tex,low+vec2(1.,0.)),part.x),
                         mix(lavaTexel(tex,low+vec2(0.,1.)),lavaTexel(tex,low+vec2(1.)),part.x),part.y);
            // Warm patches well up and cool again, carried the same way.
            if (falls) {
                float strand=sin(at.x*9.4+.7*sin(at.x*3.1+turn*t));
                float run=sin(at.y*4.6-turn*9.*t+1.7*strand);
                heat=.5+.34*run+.24*strand;
            } else {
                float swell=sin(at.x*1.31-at.y*.83+turn*t+1.3*sin(at.y*.71+turn*t));
                float eddy=cos(at.x*.59+at.y*1.67-turn*2.*t);
                heat=.5+.32*swell+.18*eddy;
            }
            return ink;
        }
        #endif

        """;

    /// <summary>The shader with each of these pieces of its text changed. Each has to be there exactly once.</summary>
    internal static string Change(string light, params (string Old, string New)[] changes)
    {
        string text = light.Replace("\r\n", "\n", StringComparison.Ordinal);
        foreach (var (old, now) in changes)
        {
            text = text.Split(old).Length == 2
                ? text.Replace(old, now, StringComparison.Ordinal)
                : throw new InvalidDataException($"Papermon's light.glsl has changed: `{old.Trim()}` isn't where it was.");
        }

        return text;
    }

    public static string Into(string light)
    {
        (string Old, string New)[] changes =
        [
            ("(Surface.w>=31. && Surface.w<=40.))", "(Surface.w>=31. && Surface.w<=42.))"),
            ("|| kind==27. || kind==28.)) {", "|| kind==27. || kind==28. || kind==41.)) {"),
            ("else if (kind!=17. && (kind<30.", "else if (kind!=17. && kind!=42. && (kind<30."),
            ("(k>=10. && k<15.))) {", "(k>=10. && k<15.) || k==41.)) {"),
            ("    vec4 px=(k<-.5 ||", "    float molten=0.,heat=0.;\n    bool pours=k==42.;\n    if (pours) k=41.;\n    vec4 px=(pours || k<-.5 ||"),
            ("#if !defined(SUN_PASS) && !defined(MIRROR_PASS)\n    if (offshore) {", """
                #if !defined(SUN_PASS) && !defined(MIRROR_PASS)
                    if (k==41.) {
                        molten=pours ? 1. : lavaMask(px.rgb);
                        px.rgb=mix(px.rgb,lavaColor(tex,pours,heat),molten);
                    }
                    if (offshore) {
                """),
            ("k==5. || k==23. || k==24.) discard;", "k==5. || k==23. || k==24. || k==41.) discard;"),
            ("k!=3. && k!=5.\n", "k!=3. && k!=5. && (k!=41. || pours)\n"),
            ("bool ground=(k==5. ||", "bool ground=(k==5. || k==41. ||"),
            ("shade(worldPos,n,k==5.)", "shade(worldPos,n,k==5. || k==41.)"),
            ("    vec3 excess=max(color-.70,vec3(0.));", """
                    if (molten>0.) {
                        // It gives its own light: shade dims it a little and night hardly at all.
                        vec3 glow=px.rgb*mix(vec3(.90,.80,.84),vec3(1.10,1.13,1.02),heat);
                        glow+=vec3(.05,.045,.0)*smoothstep(.5,.62,px.g)*heat;
                        if (pours) {
                            // Darker crust between the hot strands, a bright lip and a brighter foot.
                            float side=min(clampArea.x,clampArea.y), foot=tileUV.y-tileUV.x;
                            glow*=.80+.36*smoothstep(.15,.85,heat);
                            glow+=vec3(.20,.25,.06)*(1.-smoothstep(.02,.24,abs(tileUV.x-.34-.05*heat)));
                            glow+=vec3(.30,.36,.12)*(1.-smoothstep(.05,.42,foot+.14*heat));
                            glow*=.62+.38*smoothstep(.0,.16,side+.05*heat);
                        }
                        color=mix(color,mix(color,glow,.78),molten);
                    }
                    vec3 excess=max(color-.70,vec3(0.));
                """),
        ];
        string text = Change(light, changes);
        const string Before = "vec4 effect(";
        return text.Contains(Before, StringComparison.Ordinal)
            ? text.Insert(text.LastIndexOf(Before, StringComparison.Ordinal), Moving)
            : throw new InvalidDataException("Papermon's light.glsl has changed: it has no place for lava.");
    }
}
