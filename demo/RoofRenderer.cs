// All smooth roofs as one mesh, in the building's own material, with a
// collider so roofs can be walked on.
using System.Linq;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public sealed partial class RoofRenderer : Node3D
{
    private readonly MeshInstance3D _mesh;
    private readonly CollisionShape3D _shape = new();
    private long _shown = -1;

    public RoofRenderer(Material material)
    {
        _mesh = new MeshInstance3D { MaterialOverride = material };
        AddChild(_mesh);
        var body = new StaticBody3D { CollisionLayer = 1, CollisionMask = 1 };
        body.AddChild(_shape);
        AddChild(body);
    }

    /// <summary>Walls down hides roofs whole, so the rooms can be seen.</summary>
    public void Sync(BuildWorld world, bool wallsDown)
    {
        _mesh.Visible = !wallsDown;
        if (_shown == world.RoofVersion) return;
        _shown = world.RoofVersion;
        var data = RoofDef.Mesh(world.RoofDefs());
        _mesh.Mesh = data.IsEmpty ? null : ChunkRenderer.ToArrayMesh(data);
        _shape.Shape = data.IsEmpty ? null : _mesh.Mesh!.CreateTrimeshShape();
    }
}
