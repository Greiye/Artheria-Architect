// The ground: 16 m tiles of the editable terrain, flat ground out to the
// horizon around them, colliders for both, and the brush ring.
using System;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public sealed partial class TerrainRenderer : Node3D
{
    private const float FarSize = 240;
    // Drawn a touch low so floors laid level with the ground stay visible.
    private const float Sink = -0.02f;

    private readonly ShaderMaterial _material;
    private readonly MeshInstance3D _ring;
    private readonly ImmediateMesh _ringMesh = new();
    private Node3D? _far;
    private MeshInstance3D[] _tiles = Array.Empty<MeshInstance3D>();
    private CollisionShape3D[] _shapes = Array.Empty<CollisionShape3D>();
    private int _perSide;
    private (double ox, double oz, double size, int n) _laidOut;

    public TerrainRenderer()
    {
        Position = new Vector3(0, Sink, 0);
        _material = new ShaderMaterial
        {
            Shader = new Shader
            {
                Code = """
                    shader_type spatial;
                    render_mode diffuse_lambert, specular_disabled;
                    varying vec3 wp;
                    void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
                    void fragment() {
                        vec2 g = abs(fract(wp.xz / 0.5) - 0.5);
                        float line = smoothstep(0.46, 0.5, max(g.x, g.y));
                        float fade = clamp(1.0 - length(wp.xz) / 90.0, 0.0, 1.0);
                        ALBEDO = mix(COLOR.rgb, vec3(0.55, 0.62, 0.45), line * 0.55 * fade);
                        ROUGHNESS = 1.0;
                    }
                    """,
            },
        };
        _ring = new MeshInstance3D
        {
            Mesh = _ringMesh,
            Visible = false,
            CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
            MaterialOverride = new StandardMaterial3D
            {
                ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded,
                AlbedoColor = new Color(1f, 0.95f, 0.6f),
                CullMode = BaseMaterial3D.CullModeEnum.Disabled,
                NoDepthTest = true,
            },
        };
        AddChild(_ring);
    }

    /// <summary>Redraw every tile, with colliders.</summary>
    public void SyncAll(Terrain t)
    {
        LayOut(t);
        for (int j = 0; j < _perSide; j++)
            for (int i = 0; i < _perSide; i++) SyncTile(t, i, j, collider: true);
    }

    /// <summary>Redraw the tiles a brush dab touched. Colliders wait for SyncAll.</summary>
    public void SyncAround(Terrain t, double x, double z, double radius)
    {
        LayOut(t);
        double tile = TerrainMesh.TileQuads * t.Res, pad = radius + 2 * t.Res;
        int At(double v) => Math.Clamp((int)Math.Floor(v / tile), 0, _perSide - 1);
        for (int j = At(z - pad - t.Oz); j <= At(z + pad - t.Oz); j++)
            for (int i = At(x - pad - t.Ox); i <= At(x + pad - t.Ox); i++) SyncTile(t, i, j, collider: false);
    }

    private void SyncTile(Terrain t, int i, int j, bool collider)
    {
        var mesh = ChunkRenderer.ToArrayMesh(TerrainMesh.BuildTile(t, i, j));
        _tiles[j * _perSide + i].Mesh = mesh;
        if (collider) _shapes[j * _perSide + i].Shape = mesh.CreateTrimeshShape();
    }

    private void LayOut(Terrain t)
    {
        var want = (t.Ox, t.Oz, t.Size, t.N);
        if (_far is not null && _laidOut == want) return;
        _laidOut = want;
        foreach (var tile in _tiles) tile.QueueFree();
        _far?.QueueFree();
        _perSide = TerrainMesh.TilesPerSide(t);
        _tiles = new MeshInstance3D[_perSide * _perSide];
        _shapes = new CollisionShape3D[_tiles.Length];
        for (int k = 0; k < _tiles.Length; k++)
        {
            _tiles[k] = new MeshInstance3D { MaterialOverride = _material };
            var body = new StaticBody3D { CollisionLayer = 1, CollisionMask = 1 };
            _shapes[k] = new CollisionShape3D();
            body.AddChild(_shapes[k]);
            _tiles[k].AddChild(body);
            AddChild(_tiles[k]);
        }
        _far = new Node3D();
        AddChild(_far);
        const float h = FarSize / 2;
        float x0 = (float)t.Ox, z0 = (float)t.Oz, x1 = x0 + (float)t.Size, z1 = z0 + (float)t.Size;
        Far(-h, -h, h, z0);
        Far(-h, z1, h, h);
        Far(-h, z0, x0, z1);
        Far(x1, z0, h, z1);
    }

    private void Far(float x0, float z0, float x1, float z1)
    {
        if (x1 - x0 < 0.01f || z1 - z0 < 0.01f) return;
        var centre = new Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2);
        var grass = Color.FromHtml(Terrain.Layers[0].Color);
        var p = new[] { new Vector3(x0, 0, z0), new Vector3(x1, 0, z0), new Vector3(x0, 0, z1), new Vector3(x1, 0, z1) };
        var arrays = new Godot.Collections.Array();
        arrays.Resize((int)Mesh.ArrayType.Max);
        arrays[(int)Mesh.ArrayType.Vertex] = p;
        arrays[(int)Mesh.ArrayType.Normal] = new[] { Vector3.Up, Vector3.Up, Vector3.Up, Vector3.Up };
        arrays[(int)Mesh.ArrayType.Color] = new[] { grass, grass, grass, grass };
        arrays[(int)Mesh.ArrayType.Index] = new[] { 0, 1, 2, 1, 3, 2 };
        var mesh = new ArrayMesh();
        mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
        _far!.AddChild(new MeshInstance3D { Mesh = mesh, MaterialOverride = _material });
        var body = new StaticBody3D { CollisionLayer = 1, CollisionMask = 1 };
        body.AddChild(new CollisionShape3D
        {
            Shape = new BoxShape3D { Size = new Vector3(x1 - x0, 0.1f, z1 - z0) },
            Position = centre + new Vector3(0, -0.05f, 0),
        });
        _far.AddChild(body);
    }

    public void ShowBrush(Terrain t, double x, double z, double radius)
    {
        const int seg = 48;
        Vector3 P(int i, double r)
        {
            double a = i * Math.PI * 2 / seg, px = x + Math.Cos(a) * r, pz = z + Math.Sin(a) * r;
            return new Vector3((float)px, (float)t.HeightAt(px, pz) + 0.08f, (float)pz);
        }
        _ringMesh.ClearSurfaces();
        _ringMesh.SurfaceBegin(Mesh.PrimitiveType.TriangleStrip);
        for (int i = 0; i <= seg; i++)
        {
            _ringMesh.SurfaceAddVertex(P(i, radius));
            _ringMesh.SurfaceAddVertex(P(i, radius - 0.07));
        }
        _ringMesh.SurfaceEnd();
        _ring.Visible = true;
    }

    public void HideBrush() => _ring.Visible = false;
}
