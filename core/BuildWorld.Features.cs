// Terrain, smooth roofs, cellars and blueprint stamping. Every public edit
// here is exactly one undo step: nothing merges with the edit before it.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public sealed partial class BuildWorld
{
    /// <summary>Cell shape that marks an exported roof shell (see BuildingExport).</summary>
    public const string BakedRoofShape = "roof";

    private static long _roofVersions;
    /// <summary>Changes whenever the roof list does; unique across worlds.</summary>
    public long RoofVersion { get; private set; } = ++_roofVersions;

    private void ApplyFeatures(EditRecord r, bool forward)
    {
        if ((forward ? r.RoofsAfter : r.RoofsBefore) is { } roofs)
            SetRoofsRaw((JsonArray)JsonNode.Parse(roofs)!);
        if ((forward ? r.MarkersAfter : r.MarkersBefore) is { } markers)
            Markers = (JsonArray)JsonNode.Parse(markers)!;
        if (r.Ground.Count > 0) Terrain.Apply(r.Ground, forward);
    }

    /// <summary>Throw away the open record and put everything back.</summary>
    private void Rollback()
    {
        var r = _rec!;
        _rec = null;
        foreach (var (k, e) in r.Nodes) RawSet(k, CloneNode(e.before));
        Decor = (JsonArray)JsonNode.Parse(r.DecorBefore!)!;
        _links = r.LinksBefore!;
        ApplyFeatures(r, forward: false);
        Recompute();
    }

    private HashSet<NodeKey> WeakNodes()
    {
        Recompute();
        return AllNodes().Where(k => (Support.TryGetValue(k, out var s) ? s : double.NegativeInfinity)
            < Catalog.Materials[MatOf(k)!].MinSupport).ToHashSet();
    }

    // ---------- terrain ----------
    private Dictionary<int, VertexEdit>? _stroke;
    private List<JsonObject> _strokeDecor = new();
    private HashSet<int> _strokeMounted = new();

    public bool InTerrainStroke => _stroke is not null;

    /// <summary>One brush dab. Dabs collect until EndTerrainStroke, so a whole
    /// drag is one undo step and support is worked out once.</summary>
    public bool BrushTerrain(BrushOp op, double x, double z, double radius,
        double strength, double target = 0, int layer = 0)
    {
        if (_stroke is null)
        {
            _stroke = new();
            _strokeDecor = GroundDecor();
            _strokeMounted = MountedParts();
        }
        return Terrain.Brush(op, x, z, radius, strength, target, (byte)layer, _stroke);
    }

    /// <summary>Close the stroke: loose furniture follows the ground, and
    /// anything that lost its footing collapses. Returns what fell.</summary>
    public IReadOnlyList<NodeKey> EndTerrainStroke()
    {
        if (_stroke is not { } edits) return Array.Empty<NodeKey>();
        _stroke = null; // first: Begin closes an open stroke
        if (edits.Count == 0) return Array.Empty<NodeKey>();
        Begin();
        _rec!.Ground = edits;
        _rec.MountedBefore = _strokeMounted; // the ground has already moved under them
        DropDecorToGround(_strokeDecor);
        if (edits.Values.Any(e => e.H0 != e.H1)) Settle();
        return Commit();
    }

    /// <summary>Decor that stands straight on the ground right now.</summary>
    private List<JsonObject> GroundDecor() => Decor.OfType<JsonObject>().Where(d =>
        d["pos"] is JsonObject p && p["x"] is not null && p["y"] is not null && p["z"] is not null
        && Math.Abs(p["y"]!.GetValue<double>()
            - Terrain.HeightAt(p["x"]!.GetValue<double>(), p["z"]!.GetValue<double>())) < 0.03).ToList();

    private void DropDecorToGround(List<JsonObject> decor)
    {
        foreach (var d in decor)
        {
            var p = (JsonObject)d["pos"]!;
            double y = p["y"]!.GetValue<double>();
            double to = Terrain.HeightAt(p["x"]!.GetValue<double>(), p["z"]!.GetValue<double>());
            if (Math.Abs(to - y) < 1e-6) continue;
            p["y"] = to;
            if (d["bounds"] is JsonObject b && b["top"] is not null)
                b["top"] = b["top"]!.GetValue<double>() + to - y;
        }
    }

    /// <summary>Solid blocks from the ground up to a level top, for a grid
    /// rectangle: the top clears the highest ground inside it.</summary>
    public List<NodeKey> FoundationKeys(int x0, int z0, int x1, int z1)
    {
        (x0, x1) = (Math.Min(x0, x1), Math.Max(x0, x1));
        (z0, z1) = (Math.Min(z0, z1), Math.Max(z0, z1));
        int top = (int)Math.Floor(Terrain.RangeOverCells(x0, z0, x1, z1).max / Catalog.Cell + 1e-6) + 1;
        var keys = new List<NodeKey>();
        for (int x = x0; x < x1; x++)
            for (int z = z0; z < z1; z++)
            {
                double low = Terrain.RangeOverCells(x, z, x + 1, z + 1).min;
                for (int y = (int)Math.Floor(low / Catalog.Cell + 1e-6); y < top; y++)
                {
                    var k = NodeKey.Cell(x, y, z);
                    if (!Has(k)) keys.Add(k);
                }
            }
        return keys;
    }

    public const int MinCellar = 4; // cells: 2 m, or there is no room inside

    /// <summary>Dig a cellar under a grid rectangle and line it with block
    /// walls and a floor. The slope of the hole falls inside the wall blocks,
    /// so it never shows. Whatever stands above is left alone: if any of it
    /// would fall, nothing is dug.</summary>
    /// <returns>Null when dug, otherwise the reason it was not.</returns>
    public string? DigCellar(int x0, int z0, int x1, int z1, int depthCells, string mat)
    {
        if (!Catalog.Materials.ContainsKey(mat)) throw new ArgumentException($"Unknown material {mat}");
        (x0, x1) = (Math.Min(x0, x1), Math.Max(x0, x1));
        (z0, z1) = (Math.Min(z0, z1), Math.Max(z0, z1));
        if (x1 - x0 < MinCellar || z1 - z0 < MinCellar) return "A cellar needs at least 2 x 2 m.";
        if (Math.Abs(Terrain.Res - Catalog.Cell) > 1e-9) return "This ground is too coarse to dig a cellar.";
        double c = Catalog.Cell;
        int vi = (int)Math.Round((x0 * c - Terrain.Ox) / c), vj = (int)Math.Round((z0 * c - Terrain.Oz) / c);
        int w = x1 - x0, d = z1 - z0;
        if (vi < 0 || vj < 0 || vi + w > Terrain.N - 1 || vj + d > Terrain.N - 1)
            return "That is outside the ground you can dig.";
        var weak = WeakNodes();
        // Level with the highest ground around it, so soil never spills in.
        int top = (int)Math.Ceiling(Terrain.RangeOverCells(x0, z0, x1, z1).max / c - 1e-6);
        int floor = top - depthCells - 1;
        float dug = (float)(floor * c + c / 2); // inside the floor slab
        if (dug < Terrain.MinHeight) return "That is too deep.";

        Begin();
        var loose = GroundDecor();
        for (int j = 1; j < d; j++)
            for (int i = 1; i < w; i++)
            {
                int id = Terrain.Index(vi + i, vj + j);
                Terrain.Edit(id, Math.Min(Terrain.H[id], dug), Terrain.Layer[id], _rec!.Ground);
            }
        for (int x = x0; x < x1; x++)
            for (int z = z0; z < z1; z++)
            {
                bool wall = x == x0 || x == x1 - 1 || z == z0 || z == z1 - 1;
                for (int y = floor; y < (wall ? top : floor + 1); y++)
                {
                    var k = NodeKey.Cell(x, y, z);
                    if (!Has(k)) Set(k, new CellNode { Mat = mat });
                }
            }
        DropDecorToGround(loose);
        Settle();
        if (_rec!.Collapsed.Any(k => !weak.Contains(k)))
        {
            Rollback();
            return "The building above would fall in. Try a smaller cellar, or a stronger floor above it.";
        }
        Commit();
        return null;
    }

    // ---------- smooth roofs ----------
    private string RoofsText() => Roofs?.ToJsonString() ?? "[]";

    internal void SetRoofsRaw(JsonArray? roofs)
    {
        Roofs = roofs;
        RoofVersion = ++_roofVersions;
    }

    /// <summary>Readable roofs. Records this version can't read stay in Roofs.</summary>
    public IEnumerable<RoofDef> RoofDefs() => RoofsWithIndex().Select(r => r.roof);

    public IEnumerable<(int index, RoofDef roof)> RoofsWithIndex()
    {
        for (int i = 0; i < (Roofs?.Count ?? 0); i++)
            if (RoofDef.FromJson(Roofs![i]) is { } r) yield return (i, r);
    }

    /// <summary>Exported roof shells are dropped when the smooth roof they stand for is here.</summary>
    internal void DropBakedRoofs()
    {
        if (!RoofDefs().Any()) return;
        var baked = Cells.Where(e => e.Value.Shape is JsonValue v
            && v.TryGetValue<string>(out var s) && s == BakedRoofShape).Select(e => e.Key).ToList();
        foreach (long k in baked) Cells.Remove(k);
        if (baked.Count > 0) Recompute();
    }

    /// <summary>Roof the walls and blocks of the given nodes, or null when
    /// there are none. Roof tiles don't count toward the footprint.</summary>
    public RoofDef? RoofOver(IEnumerable<NodeKey> keys, bool hip, double pitch, string mat, bool? ridgeAlongX = null)
    {
        double x0 = double.MaxValue, z0 = double.MaxValue, x1 = double.MinValue, z1 = double.MinValue;
        double top = double.MinValue;
        var walls = new Dictionary<string, int>();
        foreach (var k in keys)
        {
            if (k.IsPiece || !Has(k)) continue;
            var (min, max) = BoxOf(k);
            top = Math.Max(top, max.Y);
            string color;
            if (k.IsWall)
            {
                var (x, _, z, a) = UnEK(k.Grid); // the wall's line, not its thickness
                x0 = Math.Min(x0, x * Catalog.Cell); z0 = Math.Min(z0, z * Catalog.Cell);
                x1 = Math.Max(x1, (a == 0 ? x + 1 : x) * Catalog.Cell);
                z1 = Math.Max(z1, (a == 1 ? z + 1 : z) * Catalog.Cell);
                color = Hex(Walls[k.Grid].Paint0) ?? Catalog.Materials[Walls[k.Grid].Mat].Color;
                walls[color] = walls.GetValueOrDefault(color) + 4; // a floor has many cells, walls decide
            }
            else
            {
                x0 = Math.Min(x0, min.X); z0 = Math.Min(z0, min.Z);
                x1 = Math.Max(x1, max.X); z1 = Math.Max(z1, max.Z);
                color = Hex(Cells[k.Grid].Paint) ?? Catalog.Materials[Cells[k.Grid].Mat].Color;
                walls[color] = walls.GetValueOrDefault(color) + 1;
            }
        }
        if (walls.Count == 0) return null;
        return new RoofDef
        {
            Hip = hip, X0 = x0, Z0 = z0, X1 = x1, Z1 = z1, Y = top, Pitch = pitch,
            Color = RoofDef.ColorFor(mat), WallColor = walls.MaxBy(e => e.Value).Key,
            RidgeAlongX = hip ? null : ridgeAlongX,
        };
    }

    private static string? Hex(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;

    /// <summary>Put a roof on. A smooth roof already on that spot is replaced,
    /// and so are roof tiles, gables and trim in its way.</summary>
    /// <returns>How many roof pieces it replaced.</returns>
    public int PlaceRoof(RoofDef roof)
    {
        Begin();
        var keep = new JsonArray();
        foreach (var n in Roofs ?? new JsonArray())
        {
            var o = RoofDef.FromJson(n);
            bool same = o is not null && Math.Abs(o.Y - roof.Y) < 0.6
                && Overlap(o.X0, o.X1, roof.X0, roof.X1) && Overlap(o.Z0, o.Z1, roof.Z0, roof.Z1);
            if (!same) keep.Add(n?.DeepClone());
        }
        keep.Add(roof.ToJson());
        int replaced = 0;
        foreach (var (id, p) in Pieces.ToList())
        {
            if (Catalog.Pieces[p.DefId].Kind is not ("roof" or "gable")) continue;
            if (p.Pos.X < roof.A - 0.3 || p.Pos.X > roof.B + 0.3
                || p.Pos.Z < roof.C - 0.3 || p.Pos.Z > roof.D + 0.3 || p.Pos.Y < roof.Y - 0.3
                || p.Pos.Y > roof.Y + roof.Rise + 1) continue;
            Set(NodeKey.Piece(id), null);
            replaced++;
        }
        SetRoofsRaw(keep);
        if (replaced > 0) Settle();
        Commit();
        return replaced;
    }

    private static bool Overlap(double a0, double a1, double b0, double b1) =>
        Math.Min(a1, b1) - Math.Max(a0, b0) > 0.05;

    public bool RemoveRoof(int index)
    {
        if (Roofs is null || index < 0 || index >= Roofs.Count) return false;
        Begin();
        var keep = (JsonArray)Roofs.DeepClone();
        keep.RemoveAt(index);
        SetRoofsRaw(keep);
        Commit();
        return true;
    }

    public bool PaintRoof(int index, string color)
    {
        if (Roofs is null || index < 0 || index >= Roofs.Count || Roofs[index] is not JsonObject) return false;
        Begin();
        var next = (JsonArray)Roofs.DeepClone();
        next[index]!["color"] = color;
        SetRoofsRaw(next);
        Commit();
        return true;
    }

    // ---------- selecting ----------
    /// <summary>Everything connected to a node: the building it belongs to.</summary>
    public HashSet<NodeKey> StructureAt(NodeKey start)
    {
        var seen = new HashSet<NodeKey>();
        if (!Has(start)) return seen;
        var todo = new Stack<NodeKey>();
        seen.Add(start);
        todo.Push(start);
        while (todo.TryPop(out var k))
            foreach (var (n, _) in Neighbors(k))
                if (Has(n) && seen.Add(n)) todo.Push(n);
        return seen;
    }

    /// <summary>Nodes inside a grid rectangle, walls on its edge included.</summary>
    public HashSet<NodeKey> NodesInRect(int x0, int z0, int x1, int z1)
    {
        double c = Catalog.Cell, e = 0.01;
        double ax = Math.Min(x0, x1) * c - e, bx = Math.Max(x0, x1) * c + e;
        double az = Math.Min(z0, z1) * c - e, bz = Math.Max(z0, z1) * c + e;
        return AllNodes().Where(k =>
        {
            var p = Centre(k);
            return p.X >= ax && p.X <= bx && p.Z >= az && p.Z <= bz;
        }).ToHashSet();
    }

    // ---------- blueprints ----------
    /// <summary>Add a piece without support or undo, while building a blueprint.</summary>
    internal void AddRaw(PieceNode p) => RawSet(NodeKey.Piece(NextPieceId), p);

    /// <summary>Why a turned blueprint can't go here, or null when it can.
    /// Walls may land on walls: two rooms share one.</summary>
    public string? StampProblem(Blueprint.Turned part, int dx, int dy, int dz)
    {
        bool grounded = false, any = false;
        foreach (long k in part.World.Cells.Keys)
        {
            var (x, y, z) = UnK(k);
            var t = NodeKey.Cell(x + dx, y + dy, z + dz);
            if (Has(t)) return "Something is in the way.";
            any = true;
            grounded |= Supported(t);
        }
        foreach (long k in part.World.Walls.Keys)
        {
            var (x, y, z, a) = UnEK(k);
            var t = NodeKey.Wall(x + dx, y + dy, z + dz, a);
            if (Has(t)) { grounded = true; continue; }
            any = true;
            grounded |= Supported(t);
        }
        foreach (var p in part.World.Pieces.Values)
        {
            var at = p.Pos + new Vec3(dx, dy, dz) * Catalog.Cell;
            foreach (var q in Pieces.Values)
                if (q.DefId == p.DefId && (q.Pos - at).Length < 0.05) return "Something is in the way.";
            any = true;
            var moved = p.Clone();
            moved.Pos = at;
            var (min, max) = PieceAabb(moved);
            grounded = grounded || min.Y <= Terrain.HighestUnder(min, max) + 0.05
                || GridTouching(min, max).Any();
        }
        if (!any) return "It is already there.";
        return grounded ? null : "It has nothing to stand on here.";

        bool Supported(NodeKey t) => !grounded && (Grounded(t) || Neighbors(t).Any(n => Has(n.key)));
    }

    /// <summary>Stamp a turned blueprint, shifted by whole cells, as one undo
    /// step. Returns what collapsed, or null when it could not be placed.</summary>
    public IReadOnlyList<NodeKey>? Stamp(Blueprint.Turned part, int dx, int dy, int dz)
    {
        if (StampProblem(part, dx, dy, dz) is not null) return null;
        var by = new Vec3(dx, dy, dz) * Catalog.Cell;
        Begin();
        var loose = part.Dug.Count > 0 ? GroundDecor() : new List<JsonObject>();
        foreach (var (vx, vz, depth) in part.Dug)
        {
            // Dug vertices sit on the 0.5 m lattice; skip any off this ground.
            double fi = ((vx + dx) * Catalog.Cell - Terrain.Ox) / Terrain.Res;
            double fj = ((vz + dz) * Catalog.Cell - Terrain.Oz) / Terrain.Res;
            int i = (int)Math.Round(fi), j = (int)Math.Round(fj);
            if (Math.Abs(fi - i) > 1e-6 || Math.Abs(fj - j) > 1e-6
                || i < 1 || j < 1 || i > Terrain.N - 2 || j > Terrain.N - 2) continue;
            int id = Terrain.Index(i, j);
            float h = (float)Math.Max(Terrain.MinHeight, (part.Ground + dy) * Catalog.Cell - depth);
            Terrain.Edit(id, Math.Min(Terrain.H[id], h), Terrain.Layer[id], _rec!.Ground);
        }
        foreach (var (k, cell) in part.World.Cells)
        {
            var (x, y, z) = UnK(k);
            Set(NodeKey.Cell(x + dx, y + dy, z + dz), cell.Clone());
        }
        foreach (var (k, wall) in part.World.Walls)
        {
            var (x, y, z, a) = UnEK(k);
            var t = NodeKey.Wall(x + dx, y + dy, z + dz, a);
            if (!Has(t)) Set(t, wall.Clone());
        }
        foreach (var p in part.World.Pieces.Values)
        {
            var q = p.Clone();
            q.Pos = p.Pos + by;
            Set(NodeKey.Piece(NextPieceId), q);
        }
        DropDecorToGround(loose);
        int next = 1;
        foreach (var d in Decor.OfType<JsonObject>())
            if (d["id"] is JsonValue v && v.TryGetValue<int>(out int i)) next = Math.Max(next, i + 1);
        var ids = new Dictionary<int, int>();
        foreach (var d in Blueprint.MoveDecor(part.World.Decor, 0, dx, dy, dz, next, ids)) Decor.Add(d);
        AddLinks(part.World.Links, ids);
        foreach (var m in Blueprint.MoveMarkers(part.World.Markers, 0, dx, dy, dz)) Markers.Add(m);
        if (part.World.RoofDefs().Any())
        {
            var roofs = (JsonArray)(Roofs?.DeepClone() ?? new JsonArray());
            foreach (var r in part.World.RoofDefs()) roofs.Add(r.Turned(0, by.X, by.Y, by.Z).ToJson());
            SetRoofsRaw(roofs);
        }
        Settle();
        return Commit();
    }
}
