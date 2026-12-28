// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// The view from low behind the player, outdoors, with the sky over it. Papermon's shaders draw it with a few additions, which do nothing in
/// Papermon's own views.
/// </summary>
internal static class LowView
{
    /// <summary>The zoom a player starts with: 22 degrees above the ground, 8 cells high.</summary>
    public const float StartZoom = .25f;

    /// <summary>How far down the picture the player stands, and how wide the lens is.</summary>
    public const float At = .66f;
    private const float Wide = MathF.PI / 180 * 40;

    // MAP_TYPE_UNDERWATER (include/constants/map_types.h)
    private const int Underwater = 5;

    /// <summary>The shadows' map lies this far north of the view's middle, and covers this many cells.</summary>
    public const float ShadowNorth = 6, ShadowExtent = 34;

    /// <summary>How much wider than Papermon's the circle is that opens in front of a hidden player.</summary>
    public const float Opening = 2.1f;

    public static readonly float InverseFocal = 2 * MathF.Tan(Wide / 2);

    /// <summary>How high the camera looks down from, for a zoom from 0, near and low, to 1, far and high.</summary>
    public static float Angle(float zoom) => MathF.PI / 180 * (18 + 16 * zoom);

    /// <summary>How many cells high the view is where the player stands.</summary>
    public static float Cells(float zoom) => 6 + 8 * zoom;

    /// <summary>Whether a map is seen this way: any under the open sky, which the sea floor isn't.</summary>
    public static bool Shows(FieldMeta map, FieldView view) => view == FieldView.Behind && map.Outdoor && !map.Cave && map.MapType != Underwater;

    /// <summary>Whether anything stands between a character whose feet are at (px, pz) and a low camera, which things further off and higher
    /// ground can hide them from. The picture itself shows whether they do.</summary>
    public static bool Hides(Field field, float px, float pz)
    {
        const int Rows = 11;
        const float Head = .9f, Rise = .32f;
        int row = (int)MathF.Floor(pz), left = (int)MathF.Floor(px - 4), right = (int)MathF.Floor(px + 4);
        float feet = field.Surface(px - .5f, pz - .78f);
        for (int z = row; z <= row + Rows; z++)
        {
            for (int x = left; x <= right; x++)
            {
                var cell = field.Cell(x, z);
                bool isThing = !cell.HasFlag(CellFlags.Void) && (cell & (CellFlags.Obstacle | CellFlags.Blocked | CellFlags.Overhead)) != 0;
                if (isThing || field.Surface(x, z) > feet + Head * .3f + (z - pz) * Rise)
                {
                    return true;
                }
            }
        }

        return false;
    }

    /// <summary>How far into the night it is, from 0 to 1, by how much light the hour takes away.</summary>
    public static float Night((float R, float G, float B) shade)
    {
        float t = Math.Clamp((shade.R * .3f + shade.G * .59f + shade.B * .11f - .12f) / .32f, 0, 1);
        return t * t * (3 - 2 * t);
    }

    /// <summary>How soon the lens blurs, beside Papermon's own, and how strongly: only far away by day, sooner and softer by night.</summary>
    public static (float Scale, float Amount) Lens(float night) => (.2f + .25f * night, 1 - .5f * night);

    // Lowers ground that's between the player and the camera (see Hills). Light and shadows keep its real height.
    private const string Sinking = """
        extern highp Image groundMap;
        extern vec2 groundFrom;
        // How high the ground lies on a cell, and the highest of those round it
        highp vec2 groundAt(highp vec2 at) {
            ivec2 cell=ivec2(floor(at-groundFrom)),size=textureSize(groundMap,0);
            return cell.x<0 || cell.y<0 || cell.x>=size.x || cell.y>=size.y ? vec2(-100.) : texelFetch(groundMap,cell,0).rg;
        }
        // Whether something is the ground itself and not what stands on it. Hoenn has lamps and houses made of the same rock as its hills
        bool isGround(float kind,highp vec3 at) {
            float k=floor(kind+.5);
            bool isRock=k==0. || k==2. || k==5. || k==19. || k==20. || k==21. || k==25. || k==28. || (k>=34. && k<=37.) || k==41.;
            return isRock && at.y<groundAt(at.xz).y+.2;
        }
        // The ground's height under something. On a bridge that's the water or land below, since the bridge isn't lowered
        highp float restsOn(highp float foot,highp vec2 ground) { return foot<ground.y+.2 ? foot : ground.x; }
        // Ground south of the player that would hide them, or have the camera in it, lies lower: a bit under half as high as the line from
        // their feet to the camera. It begins half a cell north of them, since the first row of corners south of them can lie right in front of them
        highp float sunk(highp float height,highp vec2 away) {
            highp float south=away.y,slope=.2+.6*clamp(abs(away.x)-.6,0.,7.);
            highp float under=.45*max(south,0.)*camera.x/camera.y;
            return height>under ? mix(height,under,smoothstep(-.5,slope,south)) : height;
        }
        // The same, but even within each cell, from what its four corners do. A level edge on one cell's border stays straight, so no crack
        // opens there where another piece has a corner in its middle
        highp float evenly(highp float height,highp vec2 at,highp vec2 player) {
            highp vec2 cell=floor(at),part=at-cell; cell-=player;
            return mix(mix(sunk(height,cell),sunk(height,cell+vec2(1.,0.)),part.x),
                       mix(sunk(height,cell+vec2(0.,1.)),sunk(height,cell+vec2(1.)),part.x),part.y);
        }

        """;

    // What's near the camera is cut off as it passes it, which needs the true distance. In Papermon's own views nothing gets that near.
    // What stands on the ground melts away in fine grains above the player's feet, from a third of the way to the camera until it's gone
    // before half of it. What's behind it shows, and the camera is never inside it. Ground is lowered instead.
    public static string Scene(string light) => Lava.Change(light,
        ("extern highp float extent;", "extern highp float extent;\nextern highp float lowView;\n" + Sinking),
        // An upright picture has its middle here (see Poses), and never a colour of its own. What lies on the ground, like a footprint, is white
        ("    tint=Pigment;\n", """
                tint=Pigment;
                bool isPicture=Surface.z>.5 && (Surface.w==4. || Surface.w==8. || Surface.w==26.);
                if (isPicture) tint.r=1.;

            """),
        ("    elevation-=eyeLevel;\n", """
                elevation-=eyeLevel;
                highp float lowered=0.;
            #ifndef MIRROR_PASS
                if (lowView>.5) {
                    // What stands on the ground goes down with it, and keeps its height
                    highp vec2 at=repeated ? planted : isPicture ? vec2(Pigment.r,p.z) : p.xz;
                    highp float base=(repeated ? restsOn(manual ? modelPosition.y : Placement.y,groundAt(at)) : livePose ? restsOn(Surface.x,groundAt(at))
                        : isGround(Surface.w,p) ? p.y : groundAt(isPicture ? at : p.xz-.02*Surface.xz).x)-eyeLevel;
                    if (base>0.) lowered=evenly(base,at,focus)-base;
                    elevation+=lowered;
                }
            #endif

            """),
        ("    float k=max(.25,1.0-depth*camera.w);", "    float k=lowView>.5 ? 1.0-depth*camera.w : max(.25,1.0-depth*camera.w);"),
        ("        float footK=max(.25,1.-footDepth*camera.w);", "        footDepth+=lowered*camera.x;\n        float footK=lowView>.5 ? 1.-footDepth*camera.w : max(.25,1.-footDepth*camera.w);"),
        // The ground that the player stands on stays under the circle, however high it is
        ("k!=3. && k!=5. && (k!=41. || pours)\n            && p.y>.001 && ", "k!=3. && k!=5. && (k!=41. || pours)\n            && p.y>(lowView>.5 ? eyeLevel+(surface.y>.9 ? .05 : .008) : .001) && (lowView<.5 || p.z>focus.y-.3) && "),
        ("    if (removeForeground && !ledgeFace", """
                if (lowView>.5 && p.y>eyeLevel+.3 && !isGround(surface.w,p)) {
                    float near=((p.y-eyeLevel)*camera.x+(p.z-centre.y)*camera.y)*camera.w;
                    if (smoothstep(.37,.45,near)>.01+.98*fract(52.9829189*fract(dot(floor(screen),vec2(.06711056,.00583715))))) discard;
                }
                if (removeForeground && !ledgeFace
            """.TrimEnd()));

    // The sky, how far off the ground is under it, and the land fading into it
    private const string SkyStart = """
        extern vec4 sky; // where the horizon is, from the top; whether there's a sky; how far the clouds have drifted; how far off the land fades
        extern vec4 skyLowest; // a colour of its own near the ground by day, and how much of it
        extern float skyClouds;
        extern float night;
        extern float blurAmount;
        extern float opening;
        extern vec2 layerSize; // of the picture without what's in front of the player, in pixels
        extern highp Image layerDepth;
        extern vec4 beyond; // the ground's colour past the map's rim, and how high the camera's aim is over it
        extern vec4 lean; // sin, cos, inverse distance, and how many cells high the view is
        extern float aim;
        highp float skyHash(highp vec2 p) {
            highp vec3 q=fract(vec3(p.xyx)*.1031);
            q+=dot(q,q.yzx+33.33);
            return fract((q.x+q.y)*q.z);
        }
        float skyNoise(highp vec2 p) {
            highp vec2 i=floor(p);
            vec2 f=fract(p);
            f=f*f*(3.-2.*f);
            return mix(mix(skyHash(i),skyHash(i+vec2(1.,0.)),f.x),mix(skyHash(i+vec2(0.,1.)),skyHash(i+vec2(1.,1.)),f.x),f.y);
        }
        """;

    private const string SkyEnd = """
        vec3 skyAt(vec2 uv,float warm) {
            float up=clamp((sky.x-uv.y)/.42,0.,1.);
            vec3 low=mix(mix(vec3(.80,.90,.97),vec3(.99,.76,.55),warm),vec3(.13,.16,.30),night);
            vec3 high=mix(mix(vec3(.27,.55,.90),vec3(.42,.47,.76),warm),vec3(.025,.035,.11),night);
            // Between two lights the sky isn't their grey average: rose before sunset, violet after it
            float rose=4.*warm*(1.-warm)*(1.-night),violet=4.*night*(1.-night);
            low=mix(mix(low,vec3(.97,.84,.76),.7*rose),vec3(.56,.38,.52),.8*violet);
            high=mix(mix(high,vec3(.42,.56,.86),.6*rose),vec3(.19,.17,.40),.8*violet);
            low=nearGround(low,warm);
            high=closed(high,warm);
            vec3 c=mix(low,high,pow(up,.62));
            if (uv.y<sky.x) {
                float far=1./(sky.x-uv.y+.075);
                highp vec2 p=vec2((uv.x-.5)*far*2.1+sky.z*.01,far*1.25);
                float n=skyNoise(p)*.53+skyNoise(p*2.1+4.)*.27+skyNoise(p*4.3+9.)*.14+skyNoise(p*8.7)*.06;
                float edge=cloudEdge();
                float cloud=smoothstep(edge,edge+.22,n)*smoothstep(0.,.10,up);
                vec3 white=mix(mix(vec3(1.,1.,.99),vec3(1.,.83,.72),warm),vec3(.17,.20,.33),night);
                c=mix(c,cloudBody(white,low,n,warm),cloud*cloudShare(up));
                highp vec2 g=floor(uv/pixel/3.);
                c+=night*(1.-cloud)*starShare()*step(.9965,skyHash(g))*vec3(.75,.8,.9)*smoothstep(.05,.3,up);
                c=sunAndBolt(c,uv);
            }
            return c;
        }

        // How far behind the player a level ground would be seen, below the horizon
        highp float levelAway(vec2 uv) {
            float v=(uv.y-aim)*lean.w,e=-beyond.a;
            float south=(v+e*lean.y-v*e*lean.x*lean.z)/(lean.x+v*lean.y*lean.z);
            return subject.w-south*lean.y-e*lean.x;
        }
        // The land far off, fading into the sky
        vec3 faded(vec3 c,vec2 uv,highp float seen) {
            highp float z=2.*seen-1.;
            float away=subject.w-z/(z*inverseDistance-.018);
            if (z>.9999) {
                away=1000.;
                if (uv.y>sky.x) {
                    away=levelAway(uv);
                    c=beyond.rgb*(1.-timeShade)*mix(vec3(1.),vec3(1.05,.82,.78),dusk);
                }
            }
            c=lit(c);
            if (z<=.9999) c=misted(c,uv,z/(z*inverseDistance-.018),away);
            return mix(c,skyAt(uv,dusk*(1.-night)),smoothstep(sky.w,fadeEnd,away));
        }
        """;

    // What hides the player is see-through round them, and the picture behind it keeps its own distance to the sky
    private const string OpeningShader = """
                if (sky.y>.5) {
                    float opened=(1.-.45*cutout.w)*(1.-smoothstep(.72,1.6,radius));
                    through=max(.93*opened,layer.a*mix(1.,.66,cutout.w))*smoothstep(.025,.73,cover);
                    clearView=layer.rgb;
                    // Nothing is built under some rock, which stays closed there
                    bool isBare=uv.y>sky.x && Texel(layerDepth,uv).r>.99999 && levelAway(uv)<8.;
                    if (isBare) through=layer.a*smoothstep(.025,.73,cover);
                } else c=mix(c,layer.rgb,max(circle,layer.a*mix(1.,.66,cutout.w))*smoothstep(.025,.73,cover));
        """;

    // Both pictures fade into the sky before they're mixed
    private const string FadeShader = """
            if (sky.y>.5) {
                highp float seen=distanceAt(uv);
                if (fall.x>.5 && fall.x<1.5) c=rings(c,uv,seen);
                c=faded(c,uv,Texel(geometry,uv).r);
                if (through>0.) c=mix(c,faded(clearView,uv,Texel(layerDepth,uv).r),through);
                if (fall.x>.5) c=fallen(c,uv,seen);
            }
            return vec4(c*visibility,1.);
        """;

    public static string Sky(string lens)
    {
        return Lava.Change(lens,
            ("extern vec3 probeCrown;", "extern vec3 probeCrown;\n" + SkyStart + WeatherShader.Sky + SkyEnd),
            ("    float air=light.x;", "    float air=light.x*(1.-overcast);"),
            ("float defocus=min(1.,coc*strength);", "float defocus=min(1.,coc*strength*blurAmount);"),
            ("float radius=length(offset*vec2(1.09,.94));", "float radius=length(offset*vec2(1.09,.94))/opening;"),
            ("    if (cutout.z>0. && radius<1.78) {", "    float through=0.;\n    vec3 clearView=c;\n    if (cutout.z>0. && (radius<1.78 || sky.y>.5)) {"),
            ("(uv/pixel-cutout.xy)/cutout.z;", "(uv/pixel-cutout.xy)/layerSize;"),
            ("            density=smoothstep(.7,3.8,feet+mid+head+top);", "            density=smoothstep(.7,3.8,feet+mid+head+top);\n            if (sky.y>.5) cover=max(cover,feet);"),
            ("        c=mix(c,layer.rgb,max(circle,layer.a*mix(1.,.66,cutout.w))*smoothstep(.025,.73,cover));", OpeningShader),
            ("    return vec4(c*visibility,1.);", FadeShader));
    }
}
