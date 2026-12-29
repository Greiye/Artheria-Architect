// Where a decor goes for a click: floor pieces on the half-metre grid, wall pieces flat
// on the wall's face looking into the room, ceiling pieces under whatever is overhead.
using System;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private static readonly string[] FurnishGroups = { "House", "Work", "Dungeon", "Tavern", "Cave" };
    private string _furnishGroup = "House";

    private (Vec3 pos, double yaw, bool valid) DecorPlacement(Hit hit)
    {
        double yaw = _yawSteps * BuildWorld.StepRad;
        string rule = BuilderCatalog.Decor[_toolId].Rule;
        // Picking steps along the ray, so a block's hit point is a little inside it and
        // its normal is a guess. Take both from the block's own box.
        var (point, normal) = (hit.Point, hit.Normal);
        if (hit.Key is { } key)
        {
            var (lo, hi) = key.IsPiece
                ? _world.PieceAabb(_world.Pieces[key.PieceId]) : _world.BoxOf(key);
            var origin = _camera.Position;
            var ray = (hit.Point - origin).Normalized();
            if (!key.IsPiece && RayBox(origin, ray, V(lo), V(hi), out float t, out normal))
                point = origin + ray * t;
            // The steps can miss the corner of one floor block and enter the next through
            // the side they share; that is still the floor.
            if (!key.IsPiece && !key.IsWall && normal.Y < 0.5f && point.Y > hi.Y - 0.06)
            {
                var (x, cy, z) = BuildWorld.UnK(key.Grid);
                if (!_world.Cells.ContainsKey(BuildWorld.K(x, cy + 1, z)))
                    (point.Y, normal) = ((float)hi.Y, Vector3.Up);
            }
            if (rule == "wall") return WallPlacement(key, point, normal, lo, hi);
        }
        double sx = Math.Round(point.X / 0.5) * 0.5, sz = Math.Round(point.Z / 0.5) * 0.5;
        // On a slope the ground under the snapped spot is not where the click hit.
        var pos = new Vec3(sx, hit.Ground ? _world.Terrain.HeightAt(sx, sz) : point.Y, sz);
        if (hit.Roof >= 0) return (pos, yaw, false); // nothing stands on a slope of thatch
        bool onTop = normal.Y > 0.5f;
        switch (rule)
        {
            case "wall": return (pos, yaw, false);
            case "ceiling":
                return onTop && BuilderOps.CeilingAbove(_world, pos) is { } ceiling
                    ? (new Vec3(pos.X, ceiling, pos.Z), yaw, true) : (pos, yaw, false);
            case "surface": // anywhere on a table top, not only on the grid
                return (new Vec3(point.X, point.Y, point.Z), yaw, onTop);
            default: return (pos, yaw, onTop && hit.DecorId == 0);
        }
    }

    private (Vec3, double, bool) WallPlacement(NodeKey key, Vector3 point, Vector3 n,
        Vec3 min, Vec3 max)
    {
        var camera = _camera.Position;
        if (key.IsWall) // seen over its top edge a thin wall reads as "up": use the near side
            n = BuildWorld.UnEK(key.Grid).a == 0
                ? new Vector3(0, 0, Mathf.Sign(camera.Z - point.Z))
                : new Vector3(Mathf.Sign(camera.X - point.X), 0, 0);
        double Snap(double v) => Math.Round(v / 0.25) * 0.25;
        var pos = Math.Abs(n.X) > 0.5f
            ? new Vec3(n.X > 0 ? max.X : min.X, Snap(point.Y), Snap(point.Z))
            : new Vec3(Snap(point.X), Snap(point.Y), n.Z > 0 ? max.Z : min.Z);
        return (pos, Math.Atan2(n.X, n.Z), Math.Abs(n.Y) < 0.5f);
    }
}
