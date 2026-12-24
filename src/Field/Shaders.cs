// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Godot;

namespace PapermonField;

/// <summary>
/// One of Papermon's shaders, used as its author wrote it. LÖVE's names for things (extern, Texel, Image) become what Godot's
/// RenderingDevice takes: plain settings go in one uniform block, images in binding 1 and up, and the picture drawn in set 1.
/// </summary>
internal sealed partial class Shader
{
    private static readonly Dictionary<string, (int Size, int Align)> Kinds = new()
    {
        ["float"] = (4, 4), ["bool"] = (4, 4), ["vec2"] = (8, 8), ["vec3"] = (12, 16), ["vec4"] = (16, 16),
    };

    // Set for each draw instead of once for each pass
    private static readonly HashSet<string> PerDraw = ["repeated", "tileSize"];

    [GeneratedRegex(@"^\s*extern\s+(?:highp\s+|mediump\s+)?(\w+)\s+(\w+)\s*;.*$", RegexOptions.Multiline)]
    private static partial Regex Extern();

    [GeneratedRegex(@"^\s*varying\s+(?:highp\s+|mediump\s+)?(\w+)\s+(\w+)\s*;", RegexOptions.Multiline)]
    private static partial Regex Varying();

    [GeneratedRegex(@"^\s*attribute\s+\w+\s+\w+\s*;", RegexOptions.Multiline)]
    private static partial Regex Attribute();

    private const string Push = """
        layout(push_constant) uniform Push { vec2 targetSize; vec2 tileSize; bool repeated; float pad0; float pad1; float pad2; };
        const float PI2=6.28318530718;
        """;

    private const string Scene = """
        layout(location=0) in vec3 VertexPosition;
        layout(location=1) in vec2 VertexTexCoord;
        layout(location=2) in vec4 Surface;
        layout(location=3) in vec3 Pigment;
        layout(location=4) in vec4 SampleRect;
        layout(location=5) in vec4 Placement;
        layout(location=6) in vec3 Dimensions;
        layout(location=7) in vec2 MaterialUV;
        """;

    // Pixels from the top left, as LÖVE counts them. OpenGL's depth runs from -w to w, Vulkan's from 0 to w.
    private const string SceneMain = """
        void main() {
            mat4 tp=mat4(2./targetSize.x,0.,0.,0., 0.,2./targetSize.y,0.,0., 0.,0.,1.,0., -1.,-1.,0.,1.);
            gl_Position=position(tp,vec4(VertexPosition,1.));
            gl_Position.z=.5*(gl_Position.z+gl_Position.w);
        }
        """;

    private const string Screen = """
        #version 450
        layout(location=0) out vec2 screenUV;
        void main() {
            screenUV=vec2((gl_VertexIndex<<1)&2,gl_VertexIndex&2);
            gl_Position=vec4(screenUV*2.-1.,0.,1.);
        }
        """;

    private readonly Dictionary<string, (int Offset, string Kind)> _settings = [];

    public Shader(RenderingDevice device, string name, string source, bool scene, params string[] defines)
    {
        Name = name;
        var active = Preprocess(source, defines, "VERTEX", "PIXEL");
        var block = new StringBuilder("layout(set=0,binding=0,std140) uniform Settings {\n");
        var images = new StringBuilder();
        int size = 0;
        foreach (Match m in Extern().Matches(active))
        {
            string kind = m.Groups[1].Value, setting = m.Groups[2].Value;
            if (PerDraw.Contains(setting) || _settings.ContainsKey(setting) || Images.Contains(setting))
            {
                continue;
            }

            if (kind == "Image")
            {
                Images.Add(setting);
                images.Append($"layout(set=0,binding={Images.Count}) uniform sampler2D {setting};\n");
                continue;
            }

            var (bytes, align) = Kinds[kind];
            size = (size + align - 1) / align * align;
            _settings[setting] = (size, kind);
            size += bytes;
            block.Append($"  {kind} {setting};\n");
        }

        SettingsSize = Math.Max(16, (size + 15) / 16 * 16);
        block.Append("};\n");
        string head = "#version 450\n" + Push + "\n" + (_settings.Count > 0 ? block : "") + images
            + "#define Image sampler2D\n#define Texel texture\n";
        string Stage(string define)
        {
            string text = Preprocess(source, [.. defines, define]);
            text = Attribute().Replace(Extern().Replace(text, ""), "");
            int at = 0;
            return Varying().Replace(text, m => $"layout(location={at++}) {(define == "VERTEX" ? "out" : "in")} {m.Groups[1].Value} {m.Groups[2].Value};");
        }

        string vertex = scene ? head + Scene + "\n" + Stage("VERTEX") + "\n" + SceneMain : Screen;
        string pixel = head + "layout(set=1,binding=0) uniform sampler2D MainTex;\nlayout(location=0) out vec4 result;\n"
            + (scene ? "" : "layout(location=0) in vec2 screenUV;\n") + Stage("PIXEL")
            + $"\nvoid main() {{ result=effect(vec4(1.),MainTex,{(scene ? "vec2(0.)" : "screenUV")},gl_FragCoord.xy); }}\n";
        var spirv = device.ShaderCompileSpirVFromSource(new RDShaderSource { SourceVertex = vertex, SourceFragment = pixel });
        foreach (string error in new[] { spirv.CompileErrorVertex, spirv.CompileErrorFragment })
        {
            if (error.Length > 0)
            {
                throw new InvalidOperationException($"Papermon's {name} shader didn't compile: {error}");
            }
        }

        Rid = device.ShaderCreateFromSpirV(spirv, name);
    }

    public string Name { get; }

    public Rid Rid { get; }

    public List<string> Images { get; } = [];

    public int SettingsSize { get; }

    public bool HasSettings => _settings.Count > 0;

    /// <summary>Writes one setting into a pass's bytes. A setting this variant of the shader doesn't have is left out.</summary>
    public void Set(byte[] settings, string name, params ReadOnlySpan<float> values)
    {
        if (!_settings.TryGetValue(name, out var at))
        {
            return;
        }

        if (at.Kind == "bool")
        {
            BitConverter.TryWriteBytes(settings.AsSpan(at.Offset), values[0] != 0 ? 1u : 0u);
            return;
        }

        MemoryMarshal.AsBytes(values).CopyTo(settings.AsSpan(at.Offset, Kinds[at.Kind].Size));
    }

    // Resolves the conditional parts LÖVE's compiler would. Several stages at once keep each one's declarations.
    private static string Preprocess(string source, string[] defines, params string[] stages)
    {
        if (stages.Length > 0)
        {
            return string.Join("\n", stages.Select(s => Preprocess(source, [.. defines, s])));
        }

        var known = defines.ToHashSet();
        var kept = new StringBuilder();
        var open = new Stack<(bool Outer, bool Taken, bool Now)>();
        bool on = true;
        foreach (string raw in source.Split('\n'))
        {
            string line = raw.TrimEnd('\r'), word = line.Trim();
            if (word.StartsWith("#ifdef ", StringComparison.Ordinal) || word.StartsWith("#ifndef ", StringComparison.Ordinal)
                || word.StartsWith("#if ", StringComparison.Ordinal))
            {
                bool test = word.StartsWith("#ifdef", StringComparison.Ordinal) ? known.Contains(word[7..].Trim())
                    : word.StartsWith("#ifndef", StringComparison.Ordinal) ? !known.Contains(word[8..].Trim()) : Test(word[4..], known);
                open.Push((on, test, on && test));
                on = on && test;
            }
            else if (word.StartsWith("#elif ", StringComparison.Ordinal))
            {
                var (outer, taken, _) = open.Pop();
                bool test = !taken && Test(word[6..], known);
                on = outer && test;
                open.Push((outer, taken || test, on));
            }
            else if (word == "#else")
            {
                var (outer, taken, _) = open.Pop();
                on = outer && !taken;
                open.Push((outer, true, on));
            }
            else if (word == "#endif")
            {
                on = open.Pop().Outer;
            }
            else if (on)
            {
                kept.Append(line).Append('\n');
            }
        }

        return kept.ToString();
    }

    // The conditions used are all "defined(A) || defined(B)" or "!defined(A) && !defined(B)"
    private static bool Test(string condition, HashSet<string> known)
    {
        bool One(string term)
        {
            term = term.Trim();
            bool not = term.StartsWith('!');
            string name = term.TrimStart('!').Replace("defined(", "", StringComparison.Ordinal).TrimEnd(')').Trim();
            return known.Contains(name) != not;
        }

        return condition.Contains("||", StringComparison.Ordinal) ? condition.Split("||").Any(One) : condition.Split("&&").All(One);
    }
}
