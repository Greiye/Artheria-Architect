// Animated 2D flames: CC0 flipbook billboards on existing fire sources
// (hearth, forge, stove while its cook segments are open, torch, lights).
// One shared shader material + one shared quad mesh; per-flame phase comes
// from world position hash in the shader, so draw calls stay at one per
// flame with no per-instance material. Visual layer only — export carries
// the fitting/station data as before. Sheet: assets/flames/CREDITS.md.
using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private readonly List<(MeshInstance3D quad, OmniLight3D? light, string type, int id)> _flames = new();
    private ShaderMaterial? _flameMat;
    private ArrayMesh? _flameQuad;
    private double _flameTime;

    // type -> flames in the model's own space: foot, width, height (m), casts light.
    private static readonly Dictionary<string, (Vec3 foot, float w, float h, bool light)[]>
        FlameSources = new()
        {
            ["hearth"] = One(0, 0.2, 0, 0.55f, 0.6f, true),
            ["stove"] = One(-0.16, 0.36, 0.46, 0.24f, 0.18f, true),
            ["forge"] = One(-0.21, 0.68, -0.3, 0.7f, 0.6f, true),
            ["torch"] = One(0, 0.18, 0.215, 0.24f, 0.36f, true),
            ["lantern"] = One(0, -0.44, 0, 0.12f, 0.18f, false),
            ["candle"] = One(0, 0.14, 0, 0.1f, 0.16f, false),
            ["chandelier"] = new[]
            {
                (new Vec3(0.4, -0.35, 0), 0.1f, 0.18f, false), (new Vec3(-0.4, -0.35, 0), 0.1f, 0.18f, false),
                (new Vec3(0, -0.35, 0.4), 0.1f, 0.18f, false), (new Vec3(0, -0.35, -0.4), 0.1f, 0.18f, false),
            },
            ["tavernFireplace"] = One(0, 0.3, 0.1, 0.9f, 0.9f, true),
            ["tavernCauldron"] = One(0, 0.3, 0, 1.0f, 0.5f, true),
        };

    private static (Vec3, float, float, bool)[] One(double x, double y, double z,
        float w, float h, bool light) => new[] { (new Vec3(x, y, z), w, h, light) };

    private ShaderMaterial FlameMaterial()
    {
        if (_flameMat is not null) return _flameMat;
        Texture2D? tex = null;
        string png = ProjectSettings.GlobalizePath("res://assets/flames/fire_01.png");
        if (System.IO.File.Exists(png))
        {
            var img = Image.LoadFromFile(png);
            if (img is not null) tex = ImageTexture.CreateFromImage(img);
        }
        if (tex is null)
        {
            var img = new Image();
            img.LoadPngFromBuffer(Convert.FromBase64String(FlameData.FireSheetPngBase64));
            tex = ImageTexture.CreateFromImage(img);
        }
        _flameMat = new ShaderMaterial
        {
            Shader = new Shader
            {
                Code = """
                    shader_type spatial;
                    render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
                    uniform sampler2D sheet : filter_linear, repeat_disable;
                    uniform float fps = 24.0;
                    uniform float cut_y = 1000000.0;
                    varying vec2 fuv;
                    varying float wy;
                    void vertex() {
                        // Cylindrical billboard: face camera around Y.
                        vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
                        vec3 right = normalize(vec3(VIEW_MATRIX[0][0], 0.0, VIEW_MATRIX[2][0]));
                        vec3 world = centre + right * VERTEX.x
                                   + vec3(0.0, 1.0, 0.0) * VERTEX.y;
                        VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
                        wy = world.y;
                        float phase = fract(sin(dot(centre.xz, vec2(12.9898, 78.233))) * 43758.5453) * 64.0;
                        float frame = mod(floor(TIME * fps + phase), 64.0);
                        vec2 cell = vec2(mod(frame, 8.0), floor(frame / 8.0));
                        fuv = (cell + clamp(UV, 0.01, 0.99)) / 8.0; // no bleed from the next frame
                    }
                    void fragment() {
                        if (wy > cut_y) discard; // walls-down cut plane
                        vec4 c = texture(sheet, fuv);
                        ALBEDO = c.rgb * 1.6;
                        ALPHA = c.a;
                    }
                    """,
            },
        };
        _flameMat.SetShaderParameter("sheet", tex);
        return _flameMat;
    }

    private ArrayMesh FlameQuad()
    {
        if (_flameQuad is not null) return _flameQuad;
        var arrays = new Godot.Collections.Array();
        arrays.Resize((int)Mesh.ArrayType.Max);
        arrays[(int)Mesh.ArrayType.Vertex] = new[]
        {
            new Vector3(-0.5f, 0, 0), new Vector3(0.5f, 0, 0),
            new Vector3(0.5f, 1, 0), new Vector3(-0.5f, 1, 0),
        };
        arrays[(int)Mesh.ArrayType.TexUV] = new[]
        {
            new Vector2(0, 1), new Vector2(1, 1),
            new Vector2(1, 0), new Vector2(0, 0),
        };
        arrays[(int)Mesh.ArrayType.Index] = new[] { 0, 1, 2, 0, 2, 3 };
        _flameQuad = new ArrayMesh();
        _flameQuad.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
        return _flameQuad;
    }

    /// <summary>Rebuild flame billboards from placed decor. Cheap; called
    /// after load and whenever stats refresh (edits/undo/segment change).</summary>
    private void RebuildFlames()
    {
        foreach (var (quad, light, _, _) in _flames)
        {
            quad.QueueFree();
            light?.QueueFree();
        }
        _flames.Clear();
        foreach (var n in _world.Decor)
        {
            if (n is not JsonObject d) continue;
            string? type = d["type"]?.GetValue<string>();
            if (type is null || !FlameSources.TryGetValue(type, out var sources)) continue;
            foreach (var src in sources)
            {
                var pos = V(DecorShape.ToWorld(src.foot, DecorShape.PosOf(d), DecorShape.YawOf(d)));
                var quad = new MeshInstance3D
                {
                    Mesh = FlameQuad(),
                    MaterialOverride = FlameMaterial(),
                    Position = pos,
                    Scale = new Vector3(src.w, src.h, 1),
                };
                AddChild(quad);
                OmniLight3D? light = null;
                if (src.light)
                {
                    light = new OmniLight3D
                    {
                        Position = pos + new Vector3(0, src.h * 0.5f, 0),
                        LightColor = new Color(1f, 0.62f, 0.3f),
                        LightEnergy = 1.2f,
                        OmniRange = 6f,
                    };
                    AddChild(light);
                }
                _flames.Add((quad, light, type, d["id"]?.GetValue<int>() ?? 0));
            }
        }
        UpdateFlameVisibility();
    }

    private void UpdateFlameVisibility()
    {
        // Flames slice at the same walls-down cut as the building mesh.
        _flameMat?.SetShaderParameter("cut_y", (float)(HideCut() ?? 1e6));
        // Stove burns only while its cook station segments are open.
        bool stoveOpen = BuilderCatalog.Decor["stove"].OpenSegments is { } open
                         && Array.IndexOf(open, _segment) >= 0;
        foreach (var (quad, light, type, id) in _flames)
        {
            bool on = (type != "stove" || stoveOpen) && _sim?.LightOn(id) != false;
            quad.Visible = on;
            if (light is not null) light.Visible = on;
        }
    }

    private void ProcessFlames(double delta)
    {
        _flameTime += delta;
        for (int i = 0; i < _flames.Count; i++)
            if (_flames[i].light is { } light)
                light.LightEnergy = 1.15f
                    + 0.25f * MathF.Sin((float)_flameTime * 11f + i * 2.7f)
                    + 0.12f * MathF.Sin((float)_flameTime * 23f + i * 5.1f);
    }
}
