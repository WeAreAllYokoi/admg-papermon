// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// The weather in the low view: closed clouds, mist, lightning, and rain, snow, ash or sand that scenery in front of it hides. It's added to
/// Papermon's shaders as they load. With a fair day's <see cref="Heavens"/> every part of it leaves the picture as it was.
/// </summary>
internal static class WeatherShader
{
    // Clouds up to a half are a fair day's; from there they close up
    public const string Sky = """

        extern vec4 air; // how dark the clouds are, how much the haze hides them, how thick the mist is, whether the sun is seen
        extern vec4 landLight; // what the land is multiplied by
        extern float overcast;
        extern float fadeEnd;
        extern vec4 fall; // what falls, how much, how slanted, and its own clock
        extern vec4 fallInk; // a colour of its own, and whether it has one
        extern vec4 flash; // how bright, and where the bolt is, below 0 for none
        extern vec3 eye; // the middle of the view in the world, so nothing jumps where two maps join, and how high the camera looks from
        extern float cellSize; // of a cell, in pixels

        float closing() { return smoothstep(.5,.97,skyClouds); }
        float cloudEdge() { return mix(.86-.72*skyClouds,.02,closing()); }
        float cloudShare(float up) { return mix(.88,.80*smoothstep(0.,.35,up),closing())*(1.-.7*air.y); }
        float starShare() { return 1.-smoothstep(.45,.8,skyClouds)*max(closing(),skyLowest.a); }
        vec3 hazeAt(float warm) { return mix(skyLowest.rgb*mix(vec3(1.),vec3(1.05,.86,.76),warm),skyLowest.rgb*vec3(.20,.23,.34),night); }
        vec3 nearGround(vec3 low,float warm) {
            low=mix(low,hazeAt(warm),skyLowest.a);
            return low+flash.x*vec3(.30,.33,.42)*(1.-low);
        }
        vec3 heavy(float warm) {
            float bright=1.-air.x;
            vec3 c=mix(mix(vec3(.62,.66,.72),vec3(.60,.52,.55),warm)*(.35+.75*bright),vec3(.055,.065,.115)*(.6+.6*bright),night);
            return mix(c,skyLowest.rgb*mix(.86,.19,night),air.y);
        }
        vec3 closed(vec3 high,float warm) { return mix(high,heavy(warm),max(closing(),air.y)); }
        vec3 cloudBody(vec3 white,vec3 low,float n,float warm) {
            vec3 dark=heavy(warm);
            vec3 body=mix(white,mix(dark*.72,mix(low,dark,.35)*1.10,smoothstep(.30,.68,n)),closing());
            return body+flash.x*vec3(.52,.56,.70)*smoothstep(.30,.75,n)*(1.-body);
        }
        float bolt(vec2 uv) {
            float aspect=pixel.y/pixel.x,s=flash.y*31.,y=uv.y/sky.x,b=0.;
            float trunk=flash.y*aspect+sky.x*((skyNoise(vec2(y*3.,s))-.5)*.55+(skyNoise(vec2(y*9.,s+3.))-.5)*.22+(skyNoise(vec2(y*24.,s+5.))-.5)*.07);
            for (int k=0;k<3;k++) {
                float x=trunk;
                if (k>0) {
                    float d=y-(k==1 ? .22 : .50);
                    if (d<0. || d>(k==1 ? .42 : .30)) continue;
                    x+=(k==1 ? .75 : -.85)*d*sky.x+sky.x*(skyNoise(vec2(y*16.,s+9.*float(k)))-.5)*.10*smoothstep(0.,.1,d);
                }
                float q=abs(uv.x*aspect-x),w=k==0 ? .0022 : .0013;
                b=max(b,max(1.-smoothstep(w*.5,w*1.6,q),(k==0 ? .42 : .22)*exp(-q*70.)));
            }
            return b*smoothstep(1.02,.94,y);
        }
        vec3 sunAndBolt(vec3 c,vec2 uv) {
            if (air.w>0.) {
                float r=length((uv-vec2(.70,sky.x*.38))*vec2(pixel.y/pixel.x,1.));
                vec3 disc=vec3(1.,.96,.80)*(1.-smoothstep(.026,.031,r))+vec3(1.,.80,.42)*(.55*exp(-r*9.));
                c+=air.w*(1.-smoothstep(0.,.4,night))*disc*(1.05-c);
            }
            if (flash.y>=0.) c+=bolt(uv)*flash.x*vec3(.95,.96,1.)*max(vec3(0.),1.2-c);
            return c;
        }
        // Lightning is a soft light over the land, not a white picture
        vec3 lit(vec3 c) {
            c*=landLight.rgb;
            return mix(c,max(c,vec3(.80,.86,.98)*mix(1.,.62,night)),flash.x*.34)*(1.+.12*flash.x);
        }
        // Where a pixel is in the world, from its distance
        highp vec3 placeOf(vec2 uv,highp float t) {
            highp vec2 plane=(uv-vec2(.5,aim))/pixel/cellSize;
            highp float whole=dot(lean.xy,lean.xy);
            highp vec3 ray=vec3(-plane.x*lean.z,(lean.x+plane.y*lean.y*lean.z)/whole,(lean.y-plane.y*lean.x*lean.z)/whole);
            return vec3(eye.x+plane.x,eye.z-plane.y*lean.y/whole,eye.y+plane.y*lean.x/whole)+ray*t;
        }
        // Mist drifts in banks and is thicker low down
        vec3 misted(vec3 c,vec2 uv,highp float t,float away) {
            if (air.z<=0.) return c;
            highp vec3 at=placeOf(uv,t);
            highp vec2 q=at.xz*.21+vec2(sky.z*.05,sky.z*.013);
            float bank=skyNoise(q)*.6+skyNoise(q*2.3+5.)*.4;
            float lies=air.z*smoothstep(.22,.75,bank)*(1.-smoothstep(.4,3.4,at.y-eye.z))*smoothstep(-3.,3.,away);
            return mix(c,hazeAt(dusk*(1.-night))*1.02,lies);
        }
        // Rings where rain meets level ground or water
        vec3 rings(vec3 c,vec2 uv,highp float t) {
            highp vec3 at=placeOf(uv,t);
            highp vec3 n=cross(dFdx(at),dFdy(at));
            float b=0.;
            for (int i=0;i<2;i++) {
                highp vec2 g=at.xz*(1.7+.5*float(i))+float(i)*3.7,cell=floor(g);
                vec2 f=fract(g)-.5;
                float h=skyHash(cell+float(i)*11.),age=fract(fall.w*1.7+h);
                if (skyHash(cell+floor(fall.w*1.7+h)*3.1)>fall.y*.75) continue;
                f-=.5*(vec2(h,skyHash(cell+4.))-.5);
                b=max(b,(1.-smoothstep(.008,.030,abs(length(f)-.03-.15*age)))*(1.-age));
            }
            float level=step(.93,abs(n.y)/max(length(n),1e-7)),far=1.-smoothstep(6.,16.,subject.w-t);
            return c+b*level*far*.20*mix(vec3(1.),vec3(.45,.5,.65),night);
        }
        // What falls hangs in sheets at seven distances. Scenery nearer than a sheet hides it
        vec3 fallen(vec3 c,vec2 uv,highp float t) {
            float reach=1./inverseDistance,dist=t<-27.9 ? 400. : reach-t,aspect=pixel.y/pixel.x;
            vec4 sum=vec4(0.);
            for (int i=0;i<7;i++) {
                float d=3.2*pow(1.55,float(i)),s=float(i)*13.7,wide=d*.728;
                if (d>dist) break;
                highp vec2 seen=(uv-.5)*vec2(aspect,1.)*wide,p=seen+vec2(eye.x,-eye.y*.35);
                if (fall.x<1.5) {
                    // Only by the place in the picture, or the rain would sweep sideways while the slant changes
                    p.x+=seen.y*fall.z;
                    highp vec2 g=vec2(p.x*3.1+s,p.y*.62-fall.w*7.5*(.9+.02*float(i))+s);
                    g.y+=skyHash(vec2(floor(g.x),s))*9.;
                    highp vec2 cell=floor(g);
                    vec2 f=fract(g);
                    float w=max(.030,3.41*pixel.y*wide),here=step(1.-fall.y*.62,skyHash(cell+s));
                    float a=here*(1.-smoothstep(w*.5,w,abs(f.x-.2-.6*skyHash(cell+1.3))))*smoothstep(0.,.42,f.y)*(1.-smoothstep(.46,.50,f.y))*.50;
                    sum+=(1.-sum.a)*vec4(vec3(.80,.87,.96),1.)*a;
                } else if (fall.x>3.5) {
                    vec2 blown=normalize(vec2(-fall.z,1.));
                    highp vec2 g=vec2(fall.w*4.2-dot(p,blown)*.55+s,dot(p,vec2(blown.y,-blown.x))*4.4+s);
                    g.x+=skyHash(vec2(floor(g.y),s))*9.;
                    highp vec2 cell=floor(g);
                    vec2 f=fract(g);
                    float a=step(1.-fall.y*.55,skyHash(cell+s))*(1.-smoothstep(.05,.13,abs(f.y-.5)))*smoothstep(0.,.3,f.x)*(1.-smoothstep(.5,.9,f.x))*.34;
                    sum+=(1.-sum.a)*vec4(vec3(.98,.88,.66),1.)*a;
                } else {
                    bool snows=fall.x<2.5;
                    float sinks=fall.w*(snows ? 1.05 : .62);
                    highp vec2 g=p*(snows ? 1.55 : 1.35)+vec2(sinks*fall.z+s,s-sinks);
                    for (int k=0;k<2;k++) {
                        highp vec2 q=g*(1.+.37*float(k))+float(k)*5.1,cell=floor(q);
                        vec2 o=.2+.6*vec2(skyHash(cell+s),skyHash(cell+s+2.7));
                        o.x+=.12*sin(fall.w*1.3+6.3*skyHash(cell));
                        float r=max(.032+.026*skyHash(cell+5.),1.8*pixel.y*wide);
                        vec2 e=abs(fract(q)-o);
                        float a=step(1.-fall.y*.8,skyHash(cell+s+9.))*(1.-smoothstep(r*.72,r,mix(max(e.x,e.y),length(e),.6)))*(snows ? .92 : .85);
                        sum+=(1.-sum.a)*vec4(snows ? vec3(.97,.985,1.) : mix(vec3(.80,.79,.78),vec3(.52,.51,.52),skyHash(cell+3.)),1.)*a;
                    }
                }
            }
            vec3 ink=mix(sum.rgb,fallInk.rgb*sum.a,fallInk.a);
            return c*(1.-sum.a)+ink*mix(1.,.42,night)*mix(vec3(1.),vec3(1.06,.92,.84),dusk*(1.-night))*(1.+flash.x*.5);
        }

        """;

    // Clouds hold the sun back: the shadows are soft and the evening isn't orange
    public static string Overcast(string light) => Lava.Change(light,
        ("extern vec4 displayLight;", "extern vec4 displayLight;\nextern float overcast;"),
        ("        clouds=dapple(continuousXZ-p.y*sunSlope);", """
                    clouds=mix(dapple(continuousXZ-p.y*sunSlope),1.,overcast);
                    visibility=mix(visibility,.60+.10*visibility,overcast);
                    direct=mix(direct,.80,.65*overcast);
                    float warm=dusk*(1.-.65*overcast);
            """.TrimEnd()),
        ("vec3(.324,.351,.617),dusk)*fill;", "vec3(.324,.351,.617),warm)*fill;"),
        ("vec3(1.085,.54,.183),dusk);", "vec3(1.085,.54,.183),warm);"),
        ("        float visibility=1.-Texel(softMask,shadowUV).r;\n", "        float visibility=mix(1.-Texel(softMask,shadowUV).r,.62,indoors<.5 ? overcast : 0.);\n"));

    /// <summary>Tells the lens this frame's sky and weather.</summary>
    public static void Set(Pass lens, SceneView view, FieldFrame frame, float horizon)
    {
        var (now, camera) = (frame.Heavens, view.Camera);
        var ((r, g, b), light) = (now.Horizon, now.Light);
        var ink = now.FallColour ?? default;
        lens.Set("sky", horizon, view.Low ? 1 : 0, now.Drifted ?? view.Moment, now.Fade);
        lens.Set("skyLowest", r, g, b, now.HorizonShare);
        lens.Set("skyClouds", now.Clouds);
        lens.Set("fadeEnd", now.FadeEnd);
        lens.Set("air", now.Darkness, now.Veil, now.Mist, now.Sun);
        lens.Set("landLight", light.R, light.G, light.B, 0);
        lens.Set("overcast", Shaded(view, frame));
        lens.Set("fall", now.FallAmount > 0 ? (int)now.Falls : 0, now.FallAmount, now.FallSlant, (float)(frame.Time % 7200));
        lens.Set("fallInk", ink.R, ink.G, ink.B, now.FallColour is null ? 0 : 1);
        lens.Set("flash", now.Flash, now.Bolt ?? -1, 0, 0);
        lens.Set("eye", view.Centre.X + view.Map.OriginX, view.Centre.Z + view.Map.OriginZ, camera.Lift);
        lens.Set("cellSize", camera.Scale);
    }

    /// <summary>How much of the sun clouds hold back in this view. Papermon's own views keep all of it.</summary>
    public static float Shaded(SceneView view, FieldFrame frame) => view.Low ? frame.Heavens.Overcast : 0;
}
