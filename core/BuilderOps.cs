// Builder placement helpers + cost: pure functions the UI and tests share.
// Grid coordinates are 0.5 m cells (Catalog.Cell); wall drag endpoints are
// grid points (cell corners), as in the online sandbox.
using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public sealed record PickupableDecor(int Id, string Type, Vec3 Position);

public static class BuilderOps
{
    /// <summary>Total build cost, same shape as the sandbox readout:
    /// cells/walls per-cell material price, pieces pieceCost, decor price.</summary>
    public static long Cost(BuildWorld world)
    {
        long total = 0;
        foreach (var (_, c) in world.Cells) total += Catalog.Materials[c.Mat].Price;
        foreach (var (_, w) in world.Walls) total += Catalog.Materials[w.Mat].Price;
        foreach (var (_, p) in world.Pieces)
            total += (long)Math.Ceiling(
                Catalog.Pieces[p.DefId].Cost * 2 * Catalog.Materials[p.Mat].Price);
        foreach (var n in world.Decor)
            if (n is JsonObject d && d["type"]?.GetValue<string>() is { } t
                && BuilderCatalog.Decor.TryGetValue(t, out var def))
                total += def.Price;
        foreach (var roof in world.RoofDefs()) // same rate as the roof 45 tile
            total += (long)Math.Ceiling(roof.Area * 1.5);
        return total;
    }

    /// <summary>Edge-wall (thin) or block-wall keys along an axis-aligned run
    /// between grid points (x0,z0)-(x1,z1), heightCells tall from baseY.</summary>
    public static List<NodeKey> WallRunKeys(int x0, int z0, int x1, int z1,
        int baseY, int heightCells, bool thin)
    {
        var keys = new List<NodeKey>();
        if (x0 != x1 && z0 != z1)
        {
            // L-shaped drag: snap to the dominant axis, as the sandbox does.
            if (Math.Abs(x1 - x0) >= Math.Abs(z1 - z0)) z1 = z0; else x1 = x0;
        }
        int dx = Math.Sign(x1 - x0), dz = Math.Sign(z1 - z0);
        int steps = Math.Max(Math.Abs(x1 - x0), Math.Abs(z1 - z0));
        for (int s = 0; s < steps; s++)
        {
            int gx = x0 + dx * s, gz = z0 + dz * s;
            for (int y = 0; y < heightCells; y++)
            {
                if (thin)
                    keys.Add(dx != 0
                        ? NodeKey.Wall(Math.Min(gx, gx + dx), baseY + y, gz, 0)
                        : NodeKey.Wall(gx, baseY + y, Math.Min(gz, gz + dz), 1));
                else
                    keys.Add(NodeKey.Cell(dx != 0 ? Math.Min(gx, gx + dx) : gx,
                                          baseY + y,
                                          dz != 0 ? Math.Min(gz, gz + dz) : gz));
            }
        }
        return keys;
    }

    /// <summary>Room: perimeter walls (thin or block) + one floor layer of
    /// cells inside the grid-point rectangle.</summary>
    public static List<NodeKey> RoomKeys(int x0, int z0, int x1, int z1,
        int baseY, int heightCells, bool thin)
    {
        int xa = Math.Min(x0, x1), xb = Math.Max(x0, x1);
        int za = Math.Min(z0, z1), zb = Math.Max(z0, z1);
        var keys = new List<NodeKey>();
        keys.AddRange(WallRunKeys(xa, za, xb, za, baseY, heightCells, thin));
        keys.AddRange(WallRunKeys(xb, za, xb, zb, baseY, heightCells, thin));
        keys.AddRange(WallRunKeys(xb, zb, xa, zb, baseY, heightCells, thin));
        keys.AddRange(WallRunKeys(xa, zb, xa, za, baseY, heightCells, thin));
        for (int x = xa; x < xb; x++)
            for (int z = za; z < zb; z++)
                keys.Add(NodeKey.Cell(x, baseY - 1, z)); // floor layer under walls
        return keys;
    }

    /// <summary>Stamp cells at origin cell, rotated yawSteps * 90 degrees.</summary>
    public static List<NodeKey> StampKeys(StampDef stamp, int ox, int oy, int oz,
        int yawSteps)
    {
        var keys = new List<NodeKey>();
        for (int x = 0; x < stamp.Sx; x++)
        for (int y = 0; y < stamp.Sy; y++)
        for (int z = 0; z < stamp.Sz; z++)
        {
            if (stamp.Filter is not null && !stamp.Filter(x, y, z)) continue;
            var (rx, rz) = Rotate(x, z, stamp.Sx, stamp.Sz, yawSteps);
            keys.Add(NodeKey.Cell(ox + rx, oy + y, oz + rz));
        }
        return keys;
    }

    private static (int x, int z) Rotate(int x, int z, int sx, int sz, int steps)
    {
        steps = ((steps % 4) + 4) % 4;
        return steps switch
        {
            0 => (x, z),
            1 => (sz - 1 - z, x),
            2 => (sx - 1 - x, sz - 1 - z),
            _ => (z, sx - 1 - x),
        };
    }

    /// <summary>Decor JSON in the JS shape (id assigned by PlaceDecor).</summary>
    public static JsonObject DecorJson(string type, Vec3 pos, double yaw)
    {
        var def = BuilderCatalog.Decor[type];
        double c = Catalog.Cell;
        bool rotated = Math.Abs(Math.Sin(yaw)) > 0.5;
        double w = (rotated ? def.FpD : def.FpW) * c;
        double d = (rotated ? def.FpW : def.FpD) * c;
        double baseY = def.Rule == "wall" ? pos.Y : pos.Y;
        var decor = new JsonObject
        {
            ["type"] = type,
            ["r"] = 0,
            ["pos"] = new JsonObject
                { ["x"] = pos.X, ["y"] = baseY, ["z"] = pos.Z },
            ["yaw"] = yaw,
            ["occ"] = new JsonArray(),
            ["host"] = new JsonObject { ["cells"] = new JsonArray() },
            ["bounds"] = new JsonObject
            {
                ["minx"] = pos.X - w / 2, ["maxx"] = pos.X + w / 2,
                ["minz"] = pos.Z - d / 2, ["maxz"] = pos.Z + d / 2,
                ["top"] = baseY + def.H,
            },
        };
        if (def.Pickupable) decor["pickupable"] = true;
        return decor;
    }

    /// <summary>Underside of the first block, floor or roof above a point, or null
    /// under open sky.</summary>
    public static double? CeilingAbove(BuildWorld world, Vec3 at, double reach = 12)
    {
        double c = Catalog.Cell, best = double.MaxValue;
        int x = (int)Math.Floor(at.X / c), z = (int)Math.Floor(at.Z / c);
        for (int y = (int)Math.Floor((at.Y + 1) / c); y * c <= at.Y + reach; y++)
            if (world.Cells.ContainsKey(BuildWorld.K(x, y, z))) { best = y * c; break; }
        foreach (var p in world.Pieces.Values)
            if (PieceColumn(p, at.X, at.Z) is { } span && span.lo > at.Y + 1 && span.lo <= at.Y + reach)
                best = Math.Min(best, span.lo);
        foreach (var r in world.RoofDefs()) // flat underneath, at the eaves
            if (r.TopAt(at.X, at.Z) is not null && r.Y > at.Y + 1 && r.Y <= at.Y + reach)
                best = Math.Min(best, r.Y);
        return best < double.MaxValue ? best : null;
    }

    /// <summary>Heights where the vertical line through (x, z) enters and leaves a
    /// piece's box, or null if it misses.</summary>
    public static (double lo, double hi)? PieceColumn(PieceNode p, double x, double z)
    {
        var def = Catalog.Pieces[p.DefId];
        var o = BuildWorld.PieceTransform(p, new Vec3(0, 0, 0));
        double lo = double.MinValue, hi = double.MaxValue;
        double[] half = { def.Sx / 2, def.Sy / 2, def.Sz / 2 };
        for (int i = 0; i < 3; i++)
        {
            // World direction of the piece's own axis i: a pair of parallel faces.
            var a = BuildWorld.PieceTransform(p, new Vec3(i == 0 ? 1 : 0, i == 1 ? 1 : 0, i == 2 ? 1 : 0)) - o;
            double at0 = a.X * (x - o.X) + a.Z * (z - o.Z);
            if (Math.Abs(a.Y) < 1e-9) { if (Math.Abs(at0) > half[i]) return null; continue; }
            double t0 = (-half[i] - at0) / a.Y, t1 = (half[i] - at0) / a.Y;
            lo = Math.Max(lo, Math.Min(t0, t1));
            hi = Math.Min(hi, Math.Max(t0, t1));
        }
        return lo < hi ? (o.Y + lo, o.Y + hi) : null;
    }

    /// <summary>Find the nearest catalogued pickup prop within a world-space radius.</summary>
    public static PickupableDecor? NearestPickupableDecor(JsonArray decor, Vec3 from,
        double maxDistance)
    {
        if (maxDistance < 0) throw new ArgumentOutOfRangeException(nameof(maxDistance));
        double maxDistanceSquared = maxDistance * maxDistance;
        double nearestSquared = maxDistanceSquared;
        PickupableDecor? nearest = null;
        foreach (var node in decor)
        {
            if (node is not JsonObject item) continue;
            string? type = item["type"]?.GetValue<string>();
            if (type is null || !BuilderCatalog.Decor.TryGetValue(type, out var def)
                || !def.Pickupable || item["id"] is null
                || item["pos"] is not JsonObject pos
                || pos["x"] is null || pos["y"] is null || pos["z"] is null) continue;
            double x = pos["x"]!.GetValue<double>();
            double y = pos["y"]!.GetValue<double>();
            double z = pos["z"]!.GetValue<double>();
            double dx = x - from.X, dy = y - from.Y, dz = z - from.Z;
            double distanceSquared = dx * dx + dy * dy + dz * dz;
            if (distanceSquared > nearestSquared) continue;
            nearestSquared = distanceSquared;
            nearest = new PickupableDecor(item["id"]!.GetValue<int>(), type,
                new Vec3(x, y, z));
        }
        return nearest;
    }

    /// <summary>Ghost validity: every target empty and at least one grounded
    /// or touching existing structure (unsupported placements collapse).</summary>
    public static bool PlacementValid(BuildWorld world, IReadOnlyList<NodeKey> keys)
    {
        if (keys.Count == 0) return false;
        var own = new HashSet<NodeKey>(keys);
        bool supported = false;
        foreach (var k in keys)
        {
            if (world.Has(k)) return false;
            if (world.Grounded(k)) supported = true;
            else if (!supported)
                foreach (var (nk, _) in world.Neighbors(k))
                    if (!own.Contains(nk) && world.Has(nk)) { supported = true; break; }
        }
        return supported;
    }
}
