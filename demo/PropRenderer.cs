// Draws placed decor from its GLB models: one MultiMesh per model part, so every copy of
// a chair is one draw call, plus one static body with a box collider per solid piece.
// ChunkRenderer owns it and calls Sync after each rebuild; it only does work when the
// decor changed. A missing model file falls back to a plain box of the right size.
using System.Collections.Generic;
using System.Text;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public sealed partial class PropRenderer : Node3D
{
    private sealed record Part(Mesh Mesh, Transform3D At, Material Material);

    private const string Root = "res://assets/props/";
    private readonly Dictionary<string, Part[]> _models = new();
    private readonly Dictionary<string, Texture2D?> _atlases = new();
    private readonly Dictionary<string, List<MultiMeshInstance3D>> _drawn = new();
    private readonly List<ShaderMaterial> _materials = new();
    private readonly Dictionary<bool, Shader> _shaders = new();
    private readonly Material _ghostMaterial;
    private readonly Node3D _ghost = new() { Visible = false };
    private string _ghostType = "", _signature = "";
    private StaticBody3D? _body;
    private float _cut = 1e6f;

    public PropRenderer(Material ghostMaterial)
    {
        _ghostMaterial = ghostMaterial;
        AddChild(_ghost);
    }

    public void SetCut(double? y)
    {
        _cut = (float)(y ?? 1e6);
        foreach (var m in _materials) m.SetShaderParameter("cut_y", _cut);
    }

    public void Sync(BuildWorld world)
    {
        var places = new Dictionary<string, List<Transform3D>>();
        var solids = new List<(DecorDef def, Transform3D at)>();
        var signature = new StringBuilder();
        foreach (var n in world.Decor)
        {
            if (DecorShape.DefOf(n) is not { Model: not null } def) continue;
            var decor = (JsonObject)n!;
            var pos = DecorShape.PosOf(decor);
            double yaw = DecorShape.YawOf(decor);
            string type = decor["type"]!.GetValue<string>();
            signature.Append(type).Append(pos).Append(yaw).Append(';');
            var at = Place(pos, yaw);
            if (!places.TryGetValue(type, out var list)) places[type] = list = new();
            list.Add(at);
            solids.Add((def, at));
        }
        if (signature.ToString() == _signature) return;
        _signature = signature.ToString();

        foreach (var (type, nodes) in _drawn)
            if (!places.ContainsKey(type))
                foreach (var node in nodes) node.Visible = false;
        foreach (var (type, list) in places)
        {
            var parts = PartsOf(type);
            if (!_drawn.TryGetValue(type, out var nodes))
            {
                _drawn[type] = nodes = new();
                foreach (var part in parts)
                {
                    var node = new MultiMeshInstance3D
                    {
                        Multimesh = new MultiMesh
                        {
                            TransformFormat = MultiMesh.TransformFormatEnum.Transform3D,
                            Mesh = part.Mesh,
                        },
                        MaterialOverride = part.Material,
                    };
                    AddChild(node);
                    nodes.Add(node);
                }
            }
            for (int p = 0; p < parts.Length; p++)
            {
                nodes[p].Visible = true;
                nodes[p].Multimesh.InstanceCount = list.Count;
                for (int i = 0; i < list.Count; i++)
                    nodes[p].Multimesh.SetInstanceTransform(i, list[i] * parts[p].At);
            }
        }

        _body?.QueueFree();
        _body = new StaticBody3D { CollisionLayer = 1, CollisionMask = 1 };
        AddChild(_body);
        foreach (var (def, at) in solids)
            foreach (var box in DecorShape.SolidBoxes(def))
            {
                Vector3 min = V(box.Min), max = V(box.Max);
                _body.AddChild(new CollisionShape3D
                {
                    Shape = new BoxShape3D { Size = max - min },
                    Transform = at * new Transform3D(Basis.Identity, (min + max) / 2),
                });
            }
    }

    public void ShowGhost(string type, Vec3 pos, double yaw)
    {
        if (_ghostType != type)
        {
            _ghostType = type;
            FillWithModel(_ghost, type, _ghostMaterial);
        }
        _ghost.Transform = Place(pos, yaw);
        _ghost.Visible = true;
    }

    public void ClearGhost() => _ghost.Visible = false;

    /// <summary>Replace a node's children with a decor's model.</summary>
    public void FillWithModel(Node3D holder, string type, Material? material = null)
    {
        foreach (var child in holder.GetChildren()) child.QueueFree();
        foreach (var part in PartsOf(type))
            holder.AddChild(new MeshInstance3D
            {
                Mesh = part.Mesh,
                Transform = part.At,
                MaterialOverride = material ?? part.Material,
            });
    }

    /// <summary>Add every decor's model to one mesh, for the ghost of a whole building.</summary>
    public void AppendModels(BuildWorld world, ArrayMesh into)
    {
        var tool = new SurfaceTool();
        bool any = false;
        foreach (var n in world.Decor)
        {
            if (MachineCatalog.DefOf(n) is not null && MeshBuilder.DecorBounds(n) is { } m)
            {
                Vector3 min = V(m.min), max = V(m.max);
                tool.AppendFrom(new BoxMesh { Size = max - min }, 0, new Transform3D(Basis.Identity, (min + max) / 2));
                any = true;
                continue;
            }
            if (DecorShape.DefOf(n) is not { Model: not null }) continue;
            var decor = (JsonObject)n!;
            var at = Place(DecorShape.PosOf(decor), DecorShape.YawOf(decor));
            foreach (var part in PartsOf(decor["type"]!.GetValue<string>()))
                for (int s = 0; s < part.Mesh.GetSurfaceCount(); s++, any = true)
                    tool.AppendFrom(part.Mesh, s, at * part.At);
        }
        if (any) tool.Commit(into);
    }

    // ---- models ----
    private Part[] PartsOf(string type)
    {
        if (_models.TryGetValue(type, out var known)) return known;
        var def = BuilderCatalog.Decor[type];
        var parts = new List<Part>();
        if (LoadScene($"{Root}{def.Model}.glb") is { } scene)
        {
            var scale = Transform3D.Identity.Scaled(Vector3.One * (float)def.Scale);
            Collect(scene, scale, parts, Atlas(def.Model!));
            scene.Free();
        }
        if (parts.Count == 0)
        {
            GD.PushWarning($"No model {def.Model}.glb: {def.Name} is drawn as a box");
            var box = DecorShape.Extent(def);
            Vector3 min = V(box.Min), max = V(box.Max);
            parts.Add(new Part(new BoxMesh { Size = max - min },
                new Transform3D(Basis.Identity, (min + max) / 2),
                MakeMaterial(null, null, Color.FromHtml(def.Color).SrgbToLinear())));
        }
        return _models[type] = parts.ToArray();
    }

    private void Collect(Node node, Transform3D parent, List<Part> parts, Texture2D? atlas)
    {
        var at = node is Node3D n3 ? parent * n3.Transform : parent;
        if (node is MeshInstance3D { Mesh: { } mesh })
            parts.Add(new Part(mesh, at, MakeMaterial(
                mesh.SurfaceGetMaterial(0) as BaseMaterial3D, atlas, Colors.White)));
        foreach (var child in node.GetChildren()) Collect(child, at, parts, atlas);
    }

    // The raw file works without an editor import; an exported game only has the import.
    private static Node? LoadScene(string path)
    {
        if (FileAccess.FileExists(path))
        {
            var doc = new GltfDocument();
            var state = new GltfState();
            if (doc.AppendFromFile(path, state) == Error.Ok) return doc.GenerateScene(state);
        }
        return ResourceLoader.Exists(path)
            ? ResourceLoader.Load<PackedScene>(path)?.Instantiate() : null;
    }

    // A kit with an atlas.png beside its models shares that one texture.
    private Texture2D? Atlas(string model)
    {
        string kit = model[..model.IndexOf('/')];
        if (_atlases.TryGetValue(kit, out var known)) return known;
        string path = $"{Root}{kit}/atlas.png";
        Texture2D? texture = null;
        if (FileAccess.FileExists(path))
        {
            var image = new Image();
            if (image.LoadPngFromBuffer(FileAccess.GetFileAsBytes(path)) == Error.Ok)
                texture = ImageTexture.CreateFromImage(image);
        }
        else if (ResourceLoader.Exists(path)) texture = ResourceLoader.Load<Texture2D>(path);
        return _atlases[kit] = texture;
    }

    private ShaderMaterial MakeMaterial(BaseMaterial3D? source, Texture2D? atlas, Color tint)
    {
        // The web version's kits are authored double-sided (some of their cylinders wind
        // inward); everything else culls its back faces.
        bool doubleSided = source?.CullMode == BaseMaterial3D.CullModeEnum.Disabled;
        if (!_shaders.TryGetValue(doubleSided, out var shader))
            _shaders[doubleSided] = shader = new Shader
            {
                Code = "shader_type spatial;\nrender_mode diffuse_lambert, specular_disabled"
                    + (doubleSided ? ", cull_disabled" : "") + ";\n" + """
                    uniform sampler2D atlas : source_color, hint_default_white, filter_linear_mipmap;
                    uniform vec3 tint = vec3(1.0);
                    uniform vec3 glow = vec3(0.0);
                    uniform float cut_y = 1000000.0; // walls-down plane, as the building's shader
                    varying float wy;
                    void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
                    void fragment() {
                        if (wy > cut_y) discard;
                        // The building's shader feeds its hex colours to ALBEDO unconverted, so
                        // painted models are lifted to match, or a wood table looks far darker
                        // than a wood wall. The atlas kits are drawn light already.
                        ALBEDO = pow(COLOR.rgb * tint, vec3(1.0 / 1.8)) * texture(atlas, UV).rgb;
                        EMISSION = glow;
                        ROUGHNESS = 0.95;
                    }
                    """,
            };
        var material = new ShaderMaterial { Shader = shader };
        material.SetShaderParameter("tint", new Vector3(tint.R, tint.G, tint.B));
        material.SetShaderParameter("cut_y", _cut);
        if (atlas is not null) material.SetShaderParameter("atlas", atlas);
        if (source is { EmissionEnabled: true })
        {
            var e = source.Emission.SrgbToLinear();
            material.SetShaderParameter("glow", new Vector3(e.R, e.G, e.B));
        }
        _materials.Add(material);
        return material;
    }

    private static Transform3D Place(Vec3 pos, double yaw) =>
        new(new Basis(Vector3.Up, (float)yaw), V(pos));

    private static Vector3 V(Vec3 v) => new((float)v.X, (float)v.Y, (float)v.Z);
}
