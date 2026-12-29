// Blueprints: part of a world, moved to the origin, to stamp elsewhere in
// quarter turns. The file is the JS one (core/blueprint.js, format
// "building-blueprint" v1) with two optional fields its reader ignores:
//   "ground"  the cell level the ground was at (0: nothing is below ground)
//   "dug"     [x, z, depth] per lowered ground vertex, so cellars come along
//
// Turns are worked out in QuarterTurn. Two things the JS version gets wrong
// at 90 and 270 degrees are right here: which walls swap their two paints,
// and the direction pieces and furniture turn.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public sealed class Blueprint
{
    public const string Format = "building-blueprint";
    public const int Version = 1;

    public string Name = "Blueprint";
    /// <summary>The copied part, lowest corner at the origin.</summary>
    public BuildWorld World { get; private init; } = new();
    public int SizeX { get; private init; }
    public int SizeZ { get; private init; }
    public int Ground { get; private init; }
    public List<(int x, int z, double depth)> Dug { get; private init; } = new();

    /// <summary>The blueprint after quarter turns, ready to stamp or draw.
    /// (Fx0, Fz0)-(Fx1, Fz1) is its footprint in cells.</summary>
    public sealed record Turned(BuildWorld World, int Ground, List<(int x, int z, double depth)> Dug,
        int Fx0, int Fz0, int Fx1, int Fz1);

    /// <summary>Copy the given nodes with the furniture, markers and smooth
    /// roofs that belong to them. Null when there is nothing to copy.</summary>
    public static Blueprint? Make(BuildWorld world, IReadOnlySet<NodeKey> keys, string name)
    {
        var nodes = keys.Where(world.Has).ToList();
        if (nodes.Count == 0) return null;
        double c = Catalog.Cell;
        Vec3 min = new(double.MaxValue, double.MaxValue, double.MaxValue);
        Vec3 max = new(double.MinValue, double.MinValue, double.MinValue);
        int x0 = int.MaxValue, y0 = int.MaxValue, z0 = int.MaxValue, x1 = int.MinValue, z1 = int.MinValue;
        void Grid(int ax, int ay, int az, int bx, int bz)
        {
            x0 = Math.Min(x0, ax); y0 = Math.Min(y0, ay); z0 = Math.Min(z0, az);
            x1 = Math.Max(x1, bx); z1 = Math.Max(z1, bz);
        }
        foreach (var k in nodes)
        {
            var (lo, hi) = k.IsPiece ? world.PieceAabb(world.Pieces[k.PieceId]) : world.BoxOf(k);
            min = new Vec3(Math.Min(min.X, lo.X), Math.Min(min.Y, lo.Y), Math.Min(min.Z, lo.Z));
            max = new Vec3(Math.Max(max.X, hi.X), Math.Max(max.Y, hi.Y), Math.Max(max.Z, hi.Z));
            if (k.IsPiece) continue;
            if (k.IsWall)
            {
                var (x, y, z, a) = BuildWorld.UnEK(k.Grid);
                Grid(x, y, z, a == 0 ? x + 1 : x, a == 1 ? z + 1 : z);
            }
            else
            {
                var (x, y, z) = BuildWorld.UnK(k.Grid);
                Grid(x, y, z, x + 1, z + 1);
            }
        }
        if (x0 == int.MaxValue) // pieces only
            Grid((int)Math.Floor(min.X / c + 1e-6), (int)Math.Floor(min.Y / c + 1e-6), (int)Math.Floor(min.Z / c + 1e-6),
                (int)Math.Ceiling(max.X / c - 1e-6), (int)Math.Ceiling(max.Z / c - 1e-6));
        x1 = Math.Max(x1, x0 + 1); z1 = Math.Max(z1, z0 + 1);

        // Where the ground was: only matters when part of it is below ground.
        int level = (int)Math.Round(world.Terrain.RangeOverCells(x0, z0, x1, z1).max / c);
        int ground = Math.Max(0, level - y0);
        var dug = new List<(int, int, double)>();
        if (ground > 0 && !world.Terrain.IsLevel)
            for (int x = x0; x <= x1; x++)
                for (int z = z0; z <= z1; z++)
                {
                    double depth = level * c - world.Terrain.HeightAt(x * c, z * c);
                    if (depth > c) dug.Add((x - x0, z - z0, Math.Round(depth, 3)));
                }

        var part = new BuildWorld();
        var by = new Vec3(-x0, -y0, -z0) * c;
        foreach (var k in nodes)
        {
            if (k.IsPiece)
            {
                var p = world.Pieces[k.PieceId].Clone();
                p.Pos += by;
                part.AddRaw(p);
            }
            else if (k.IsWall)
                part.Walls[QuarterTurn.Key(k.Grid, 0, -x0, -y0, -z0)] = world.Walls[k.Grid].Clone();
            else
                part.Cells[QuarterTurn.Key(k.Grid, 0, -x0, -y0, -z0)] = world.Cells[k.Grid].Clone();
        }
        bool Inside(double x, double y, double z, double pad) =>
            x >= min.X - pad && x <= max.X + pad && y >= min.Y - pad && y <= max.Y + pad
            && z >= min.Z - pad && z <= max.Z + pad;
        bool Mine(JsonNode? n, JsonNode? at, double pad) => n is JsonObject && at is JsonObject p
            && Num(p["x"]) is { } x && Num(p["y"]) is { } y && Num(p["z"]) is { } z && Inside(x, y, z, pad);
        foreach (var d in MoveDecor(new JsonArray(world.Decor.Where(d => Mine(d, d?["pos"], 0.3))
                     .Select(d => d!.DeepClone()).ToArray()), 0, -x0, -y0, -z0, null))
            part.Decor.Add(d);
        part.AddLinks(world.Links); // only those with both ends inside
        foreach (var m in MoveMarkers(new JsonArray(world.Markers.Where(m => Mine(m, m, 0.5))
                     .Select(m => m!.DeepClone()).ToArray()), 0, -x0, -y0, -z0))
            part.Markers.Add(m);
        var roofs = world.RoofDefs().Where(r => Inside((r.X0 + r.X1) / 2, r.Y, (r.Z0 + r.Z1) / 2, 0.1))
            .Select(r => (JsonNode)r.Turned(0, by.X, by.Y, by.Z).ToJson()).ToArray();
        if (roofs.Length > 0) part.SetRoofsRaw(new JsonArray(roofs));
        return new Blueprint
        {
            Name = name, World = part, SizeX = x1 - x0, SizeZ = z1 - z0, Ground = ground, Dug = dug,
        };
    }

    public Turned Turn(int r)
    {
        r = QuarterTurn.Mod(r);
        var w = new BuildWorld();
        foreach (var (k, cell) in World.Cells) w.Cells[QuarterTurn.Key(k, r, 0, 0, 0)] = cell.Clone();
        foreach (var (k, wall) in World.Walls)
        {
            var (x, y, z, a) = BuildWorld.UnEK(k);
            var (nx, nz, axis, flip) = QuarterTurn.Wall(x, z, a, r);
            var n = wall.Clone();
            if (flip) (n.Paint0, n.Paint1) = (n.Paint1, n.Paint0);
            w.Walls[BuildWorld.EK(nx, y, nz, axis)] = n;
        }
        foreach (var p in World.Pieces.Values)
        {
            var q = p.Clone();
            var (px, pz) = QuarterTurn.Point(p.Pos.X, p.Pos.Z, r);
            q.Pos = new Vec3(px, p.Pos.Y, pz);
            q.Yaw = QuarterTurn.Yaw(p.Yaw, r);
            w.AddRaw(q);
        }
        foreach (var d in MoveDecor(World.Decor, r, 0, 0, 0, null)) w.Decor.Add(d);
        w.AddLinks(World.Links);
        foreach (var m in MoveMarkers(World.Markers, r, 0, 0, 0)) w.Markers.Add(m);
        var roofs = World.RoofDefs().Select(f => (JsonNode)f.Turned(r, 0, 0, 0).ToJson()).ToArray();
        if (roofs.Length > 0) w.SetRoofsRaw(new JsonArray(roofs));
        var dug = Dug.Select(v =>
        {
            var (x, z) = QuarterTurn.Point(v.x, v.z, r);
            return ((int)x, (int)z, v.depth);
        }).ToList();
        var (ax, az) = QuarterTurn.Point(0, 0, r);
        var (bx, bz) = QuarterTurn.Point(SizeX, SizeZ, r);
        return new Turned(w, Ground, dug, (int)Math.Min(ax, bx), (int)Math.Min(az, bz),
            (int)Math.Max(ax, bx), (int)Math.Max(az, bz));
    }

    /// <summary>Decor rows turned and shifted. With a first id they are
    /// renumbered, and decor standing on decor follows its host's new id.</summary>
    internal static List<JsonObject> MoveDecor(JsonArray decor, int r, int dx, int dy, int dz, int? firstId,
        Dictionary<int, int>? ids = null)
    {
        double c = Catalog.Cell;
        var rows = decor.OfType<JsonObject>().Select(d => (JsonObject)d.DeepClone()).ToList();
        ids ??= new(); // old id to new
        if (firstId is { } next)
            foreach (var d in rows)
            {
                if (Num(d["id"]) is { } old) ids[(int)old] = next;
                d["id"] = next++;
            }
        foreach (var d in rows)
        {
            if (d["pos"] is JsonObject p && Num(p["x"]) is { } x && Num(p["z"]) is { } z)
            {
                var (nx, nz) = QuarterTurn.Point(x, z, r);
                p["x"] = nx + dx * c;
                p["y"] = (Num(p["y"]) ?? 0) + dy * c;
                p["z"] = nz + dz * c;
            }
            if (r != 0)
            {
                d["yaw"] = QuarterTurn.Yaw(Num(d["yaw"]) ?? 0, r);
                if (d["r"] is not null) d["r"] = QuarterTurn.Mod((int)(Num(d["r"]) ?? 0) - r);
            }
            if (d["bounds"] is JsonObject b && Num(b["minx"]) is { } ax && Num(b["maxx"]) is { } bx
                && Num(b["minz"]) is { } az && Num(b["maxz"]) is { } bz)
            {
                var (px, pz) = QuarterTurn.Point(ax, az, r);
                var (qx, qz) = QuarterTurn.Point(bx, bz, r);
                b["minx"] = Math.Min(px, qx) + dx * c; b["maxx"] = Math.Max(px, qx) + dx * c;
                b["minz"] = Math.Min(pz, qz) + dz * c; b["maxz"] = Math.Max(pz, qz) + dz * c;
                b["top"] = (Num(b["top"]) ?? 0) + dy * c;
            }
            MoveKeys(d["occ"] as JsonArray, r, dx, dy, dz);
            if (d["host"] is JsonObject host)
            {
                MoveKeys(host["cells"] as JsonArray, r, dx, dy, dz);
                if (Num(host["decor"]) is { } on && ids.TryGetValue((int)on, out int now)) host["decor"] = now;
            }
        }
        return rows;
    }

    // Grid keys are numbers; piece keys ("p12") are strings and stay as they are.
    private static void MoveKeys(JsonArray? keys, int r, int dx, int dy, int dz)
    {
        for (int i = 0; i < (keys?.Count ?? 0); i++)
            if (Num(keys![i]) is { } k) keys[i] = QuarterTurn.Key((long)k, r, dx, dy, dz);
    }

    internal static List<JsonObject> MoveMarkers(JsonArray markers, int r, int dx, int dy, int dz)
    {
        double c = Catalog.Cell;
        string[] sides = { "e", "s", "w", "n" }; // the order quarter turns take them: +x, +z, -x, -z
        var rows = new List<JsonObject>();
        foreach (var n in markers)
        {
            if (n?.DeepClone() is not JsonObject m) continue;
            var (x, z) = QuarterTurn.Point(Num(m["x"]) ?? 0, Num(m["z"]) ?? 0, r);
            m["x"] = x + dx * c;
            m["y"] = (Num(m["y"]) ?? 0) + dy * c;
            m["z"] = z + dz * c;
            if (r != 0 && m["side"] is JsonValue v && v.TryGetValue<string>(out var side)
                && Array.IndexOf(sides, side) is var at and >= 0)
                m["side"] = sides[(at + QuarterTurn.Mod(r)) % 4];
            if (r != 0 && Num(m["yaw"]) is { } yaw) m["yaw"] = QuarterTurn.Yaw(yaw, r);
            rows.Add(m);
        }
        return rows;
    }

    private static double? Num(JsonNode? n) =>
        n is JsonValue v ? v.TryGetValue<double>(out var d) ? d
            : v.TryGetValue<long>(out var l) ? l : v.TryGetValue<int>(out var i) ? i : null : null;

    // ---------- file ----------
    public JsonObject ToJson()
    {
        var save = World.Serialize(includeExtra: false);
        var o = new JsonObject
        {
            ["format"] = Format, ["version"] = Version, ["name"] = Name,
            ["size"] = new JsonArray(SizeX, SizeZ),
        };
        if (save["links"] is { } links) o["links"] = links.DeepClone();
        foreach (string f in new[] { "cells", "walls", "pieces", "decor", "roofs", "markers", "mats" })
            o[f] = save[f]?.DeepClone() ?? new JsonArray();
        if (Ground > 0) o["ground"] = Ground;
        if (Dug.Count > 0)
            o["dug"] = new JsonArray(Dug.Select(v => (JsonNode)new JsonArray(v.x, v.z, v.depth)).ToArray());
        return o;
    }

    public string ToText() => ToJson().ToJsonString(new JsonSerializerOptions { WriteIndented = false });

    /// <summary>Throws FormatException for anything that is not a blueprint file.</summary>
    public static Blueprint Parse(string text)
    {
        try
        {
            if (JsonNode.Parse(text) is not JsonObject o || (o["format"] as JsonValue)?.ToString() != Format)
                throw new FormatException("Not a blueprint file");
            if ((Num(o["version"]) ?? 0) > Version) throw new FormatException("This blueprint is from a newer version");
            var world = new BuildWorld();
            world.Load(o);
            if (world.Cells.Count + world.Walls.Count + world.Pieces.Count == 0)
                throw new FormatException("This blueprint is empty");
            var size = (JsonArray)o["size"]!;
            return new Blueprint
            {
                Name = (o["name"] as JsonValue)?.ToString() ?? "Blueprint",
                World = world, SizeX = Math.Max(1, (int)Num(size[0])!), SizeZ = Math.Max(1, (int)Num(size[1])!),
                Ground = (int)(Num(o["ground"]) ?? 0),
                Dug = (o["dug"] as JsonArray ?? new JsonArray()).OfType<JsonArray>()
                    .Select(v => ((int)Num(v[0])!, (int)Num(v[1])!, (double)Num(v[2])!)).ToList(),
            };
        }
        catch (Exception e) when (e is JsonException or InvalidOperationException or InvalidCastException
            or NullReferenceException or ArgumentException)
        {
            throw new FormatException("This blueprint file is damaged", e);
        }
    }
}
