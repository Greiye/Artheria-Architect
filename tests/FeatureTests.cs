// Blueprints, terrain and smooth roofs.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;

static class FeatureTests
{
    public static void Run(Action<bool, string> check)
    {
        Turns(check); Blueprints(check); Ground(check); Cellars(check); Roofs(check); Exports(check); Furniture(check); Machines(check); Walking(check);
    }

    static bool Near(double a, double b, double e = 1e-6) => Math.Abs(a - b) < e;
    static bool Near(Vec3 a, Vec3 b, double e = 1e-6) => (a - b).Length < e;

    /// <summary>Every triangle clockwise seen from the side its normals face (Godot's front).</summary>
    static bool GodotFront(MeshData m)
    {
        Vec3 At(float[] v, int i) => new(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]);
        for (int t = 0; t < m.Indices.Length; t += 3)
        {
            Vec3 a = At(m.Vertices, m.Indices[t]), b = At(m.Vertices, m.Indices[t + 1]) - a,
                c = At(m.Vertices, m.Indices[t + 2]) - a, n = At(m.Normals, m.Indices[t]);
            var x = new Vec3(b.Y * c.Z - b.Z * c.Y, b.Z * c.X - b.X * c.Z, b.X * c.Y - b.Y * c.X);
            if (x.Length < 1e-9 || x.X * n.X + x.Y * n.Y + x.Z * n.Z >= 0) return false;
        }
        return m.Indices.Length > 0;
    }

    static void Furniture(Action<bool, string> check)
    {
        // A wall torch and a forge, turned: the models and the forge's approach
        // point must land where the building's own geometry lands.
        var w = new BuildWorld();
        w.Place(BuilderOps.RoomKeys(-4, -4, 4, 4, 0, 5, thin: true), "wood");
        w.PlaceDecor(BuilderOps.DecorJson("torch", new Vec3(1.5, 1.5, 1.925), Math.PI));
        w.PlaceDecor(BuilderOps.DecorJson("forge", new Vec3(-0.5, 0, 0), -Math.PI / 2));
        bool ok = true;
        for (int r = 0; r < 4; r++)
        {
            var turned = new BuildWorld();
            foreach (var d in Blueprint.MoveDecor(w.Decor, r, 2, 1, 0, null)) turned.Decor.Add(d);
            Vec3 T(Vec3 p) { var (x, z) = QuarterTurn.Point(p.X, p.Z, r); return new Vec3(x + 1, p.Y + 0.5, z); }
            for (int i = 0; i < 2; i++)
            {
                var a = MeshBuilder.DecorBounds(w.Decor[i])!.Value;
                var b = MeshBuilder.DecorBounds(turned.Decor[i])!.Value;
                ok &= Near(T((a.min + a.max) * 0.5), (b.min + b.max) * 0.5, 1e-6);
            }
            ok &= Near(T(Stations.Derive(w)[0].Approach), Stations.Derive(turned)[0].Approach, 1e-6);
        }
        check(ok, "blueprint: models and work spots turn with the building");

        check(BuilderOps.CeilingAbove(w, new Vec3(0, 0, 0)) is null, "ceiling: open house has none");
        w.PlaceRoof(w.RoofOver(w.StructureAt(w.AllNodes().First()), false, 45, "thatch")!);
        double eaves = w.RoofDefs().First().Y;
        check(BuilderOps.CeilingAbove(w, new Vec3(0, 0, 0)) is { } y && Near(y, eaves)
            && BuilderOps.CeilingAbove(w, new Vec3(9, 0, 0)) is null, "ceiling: a smooth roof counts as one");
    }

    static void Machines(Action<bool, string> check)
    {
        int Place(BuildWorld b, string type, Vec3 at, double yaw = 0, bool wall = false) =>
            b.PlaceDecor(MachineCatalog.PartJson(type, at, yaw, wall));

        // ---- ground edits ----
        var w = new BuildWorld();
        for (int i = 0; i < 10; i++) w.BrushTerrain(BrushOp.Raise, 0, 0, 6, 0.3);
        w.EndTerrainStroke();
        double top = w.Terrain.HeightAt(0, 0);
        int plate = Place(w, "logic_plate", new Vec3(0, top, 0)), gate = Place(w, "logic_or", new Vec3(20, 0, 0));
        check(top > 1 && w.Mounted(w.Decor[0]!)
            && !w.Mounted(MachineCatalog.PartJson("logic_or", new Vec3(0, top + 0.5, 0), 0)), "machines: stand on a hill, not above it");
        w.CycleLink(plate, gate);
        w.BrushTerrain(BrushOp.Lower, 0, 0, 6, 0.5);
        w.EndTerrainStroke();
        check(w.Decor.Count == 2 && w.Links.Count == 1 && w.Mounted(w.Decor[0]!), "machines: follow the ground down");
        w.Undo();
        // A lever on a block that rests on the hill falls with it when the hill goes.
        int y = (int)Math.Floor(top / 0.5);
        w.Place(new[] { NodeKey.Cell(0, y, 0), NodeKey.Cell(0, y + 1, 0) }, "stone");
        int lever = Place(w, "logic_lever", new Vec3(0.25, (y + 1.1) * 0.5, 0.5), 0, true);
        w.CycleLink(lever, gate);
        string before = w.Serialize().ToJsonString();
        for (int i = 0; i < 10; i++) w.BrushTerrain(BrushOp.Lower, 0, 0, 6, 0.5);
        w.EndTerrainStroke();
        bool fell = w.Cells.Count == 0 && w.Decor.Count == 2 && w.Links.Count == 1;
        w.Undo();
        check(fell && w.Decor.Count == 3 && w.Links.Count == 2 && w.Cells.Count == 2
            && w.Serialize()["links"]!.ToJsonString() == JsonNode.Parse(before)!["links"]!.ToJsonString(),
            "machines: digging away the hill drops the lever and its link, one undo");

        // ---- blueprints ----
        w = new BuildWorld();
        w.Place(BuilderOps.RoomKeys(0, 0, 8, 8, 0, 5, thin: true), "wood");
        double face = w.Thin / 2;
        int a = Place(w, "logic_lever", new Vec3(2, 1, face), 0, true), b = Place(w, "logic_button", new Vec3(3, 1, face), 0, true);
        int latch = Place(w, "logic_latch", new Vec3(2.5, 1.6, face), 0, true);
        int door = Place(w, "mech_door", new Vec3(2, 0, 3), 0), far = Place(w, "logic_or", new Vec3(30, 0, 0));
        w.CycleLink(a, latch); w.CycleLink(b, latch); w.CycleLink(b, latch); // b resets
        w.CycleLink(latch, door); w.CycleLink(a, far); w.CycleLink(far, door);
        var made = Blueprint.Make(w, w.AllNodes().ToHashSet(), "Vault")!;
        var bp = Blueprint.Parse(made.ToText());
        check(bp.World.Decor.Count == 4 && bp.World.Links.Count == 3, "blueprint: keeps only links with both ends inside");
        bool ok = true;
        for (int r = 0; r < 4; r++)
        {
            var t = bp.Turn(r);
            int was = w.Links.Count, decor = w.Decor.Count;
            ok &= w.Stamp(t, 30 + 12 * r - t.Fx0, 0, 20 - t.Fz0) is not null && w.Links.Count == was + 3;
            var added = w.Links.Skip(was).ToList();
            string Type(int id) => MachineCatalog.TypeOf(w.Decor.First(d => d!["id"]!.GetValue<int>() == id))!;
            ok &= string.Join(" ", added.Select(l => $"{Type(l.From)}>{Type(l.To)}:{l.Port}"))
                == "logic_lever>logic_latch: logic_button>logic_latch:reset logic_latch>mech_door:";
            ok &= added.All(l => l.From > far && l.To > far) && w.Decor.Skip(decor).All(d => w.Mounted(d!));
            var sim = new LogicSim(w);
            sim.Use(added[0].From);
            for (int i = 0; i < 100; i++) sim.Update(LogicSim.StepSeconds);
            ok &= sim.Openness(added[2].To) > 0.9 && sim.Openness(door) < 0.1;
            sim.Use(added[0].From);
            w.Undo();
            ok &= w.Links.Count == was && w.Decor.Count == decor;
            w.Redo();
            ok &= w.Links.Count == was + 3 && w.Decor.Count == decor + 4;
        }
        check(ok, "blueprint: a stamped copy's lever works its own door, at every turn, in one undo step");
    }

    static void Walking(Action<bool, string> check)
    {
        var w = new BuildWorld();
        for (int i = 0; i < 6; i++) w.BrushTerrain(BrushOp.Raise, 0, 0, 10, 0.3);
        w.EndTerrainStroke();
        w.PlaceDecor(BuilderOps.DecorJson("stove", new Vec3(0, w.Terrain.HeightAt(0, 0), 0), 0));
        var from = new Vec3(-9, w.Terrain.HeightAt(-9, 0), 0);
        var nav = new NavGrid(w, new[] { from }, ground: w.Terrain.HeightAt);
        int start = nav.Nearest(from, 1);
        var ways = nav.WaysFrom(start);
        int spot = nav.SpotFor(Stations.Derive(w)[0], ways);
        check(w.Terrain.HeightAt(0, 0) > 1 && start >= 0 && spot >= 0
            && nav.PathTo(spot, ways).ToList() is { Count: > 1 } path
            && path.All(p => Near(p.Y, w.Terrain.HeightAt(p.X, p.Z), 0.02)) && path[^1].Y > 1,
            "pathfinding: walks up a hill to a stove, feet on the ground");
        // Corners are not enough: the line between them must stay near the ground too.
        var way = nav.PathTo(spot, ways).ToList();
        double off = 0;
        for (int i = 1; i < way.Count; i++)
            for (double t = 0; t <= 1; t += 0.05)
            {
                var p = way[i - 1] + (way[i] - way[i - 1]) * t;
                off = Math.Max(off, Math.Abs(p.Y - w.Terrain.HeightAt(p.X, p.Z)));
            }
        check(off < 0.2, $"pathfinding: stays on the slope between corners ({off:0.00} m off)");
    }

    static void Turns(Action<bool, string> check)
    {
        // Compare the wall table with geometry: turn the middle of the wall and
        // a point on its painted side, and see where they land.
        bool ok = true;
        for (int r = 0; r < 4; r++)
            for (int a = 0; a < 2; a++)
            {
                const int x = 3, z = -5;
                double mx = a == 0 ? x + 0.5 : x, mz = a == 0 ? z : z + 0.5;
                double sx = a == 0 ? mx : mx - 0.1, sz = a == 0 ? mz - 0.1 : mz; // side 0
                var (tx, tz) = QuarterTurn.Point(mx, mz, r);
                var (px, pz) = QuarterTurn.Point(sx, sz, r);
                var (nx, nz, na, flip) = QuarterTurn.Wall(x, z, a, r);
                ok &= Near(tx, na == 0 ? nx + 0.5 : nx) && Near(tz, na == 0 ? nz : nz + 0.5);
                double side = na == 0 ? pz - tz : px - tx;
                ok &= flip == side > 0;
            }
        check(ok, "turns: walls land right and swap paint only when their sides swap");

        ok = true;
        for (int r = 0; r < 4; r++)
        {
            var p = new PieceNode { DefId = "roof45", Mat = "wood", Pos = new Vec3(1, 2, 3), Yaw = 0.4, PitchSteps = 1, RollSteps = 2 };
            var (px, pz) = QuarterTurn.Point(p.Pos.X, p.Pos.Z, r);
            var q = p.Clone(); q.Pos = new Vec3(px, 2, pz); q.Yaw = QuarterTurn.Yaw(p.Yaw, r);
            var from = BuildWorld.PieceCorners(p); var to = BuildWorld.PieceCorners(q);
            for (int i = 0; i < 8; i++)
            {
                var (cx, cz) = QuarterTurn.Point(from[i].X, from[i].Z, r);
                ok &= Near(new Vec3(cx, from[i].Y, cz), to[i]);
            }
        }
        check(ok, "turns: a tilted piece turns as a rigid body");
    }

    static BuildWorld Hut()
    {
        var w = new BuildWorld();
        w.Place(BuilderOps.RoomKeys(2, 3, 10, 9, 1, 5, thin: true), "wood");
        w.Carve(BuilderOps.WallRunKeys(4, 3, 6, 3, 1, 4, thin: true));
        w.Walls[BuildWorld.EK(10, 2, 4, 1)].Paint0 = "#112233";
        w.Walls[BuildWorld.EK(10, 2, 4, 1)].Paint1 = "#445566";
        w.PlaceDecor(BuilderOps.DecorJson("bed", new Vec3(2, 0.5, 3), 0));
        w.PlaceRoof(w.RoofOver(w.StructureAt(NodeKey.Cell(3, 0, 4)), false, 45, "thatch")!);
        return w;
    }

    /// <summary>The save with its rows sorted: dictionary order means nothing.</summary>
    static string Text(BuildWorld w)
    {
        var o = w.Serialize();
        foreach (string f in new[] { "cells", "walls", "pieces" })
            o[f] = new JsonArray(((JsonArray)o[f]!).Select(n => n!.ToJsonString()).Order(StringComparer.Ordinal)
                .Select(t => JsonNode.Parse(t)).ToArray());
        return o.ToJsonString();
    }

    static void Blueprints(Action<bool, string> check)
    {
        var w = Hut();
        var hut = w.StructureAt(NodeKey.Cell(3, 0, 4));
        w.Place(new[] { NodeKey.Cell(40, 0, 40) }, "stone");
        check(hut.Count == w.Cells.Count + w.Walls.Count - 1, "blueprint: picks the building, not its neighbour");
        var bp = Blueprint.Make(w, hut, "Hut")!;
        check(bp.SizeX == 8 && bp.SizeZ == 6 && bp.World.Decor.Count == 1 && bp.World.RoofDefs().Count() == 1,
            "blueprint: size, furniture and roof come along");
        var again = Blueprint.Parse(bp.ToText());
        check(again.ToText() == bp.ToText(), "blueprint: file round-trip");

        for (int r = 0; r < 4; r++)
        {
            var t = again.Turn(r);
            string before = Text(w);
            int cells = w.Cells.Count, walls = w.Walls.Count;
            var fell = w.Stamp(t, 30 - t.Fx0, -t.Ground, 5 - t.Fz0);
            bool ok = fell is { Count: 0 } && w.Cells.Count == 2 * cells - 1 && w.Walls.Count == 2 * walls
                && w.Decor.Count == 2 && w.RoofDefs().Count() == 2;
            // Turning on by the rest of the circle gives the original back.
            var back = Blueprint.Make(w, w.StructureAt(new NodeKey(
                QuarterTurn.Key(t.World.Cells.Keys.First(), 0, 30 - t.Fx0, -t.Ground, 5 - t.Fz0), 0)), "Hut")!.Turn(4 - r);
            ok &= back.World.Walls.Values.Count(x => x.Paint0?.ToString() == "#112233" && x.Paint1?.ToString() == "#445566") == 1;
            var bed = (JsonObject)w.Decor[1]!;
            var b = (JsonObject)bed["bounds"]!;
            bool wide = b["maxx"]!.GetValue<double>() - b["minx"]!.GetValue<double>()
                > b["maxz"]!.GetValue<double>() - b["minz"]!.GetValue<double>();
            ok &= wide == (r % 2 == 1) && bed["id"]!.GetValue<int>() == 2;
            var roof = w.RoofDefs().Last();
            ok &= roof.AlongX == (r % 2 == 0) && Near(roof.X0, 15) && Near(roof.Z0, 2.5);
            string after = Text(w);
            bool undone = w.Undo() && Text(w) == before, redone = w.Redo() && Text(w) == after;
            ok &= undone & redone & w.Undo();
            check(ok, $"blueprint: stamped at {r * 90} degrees, undone and redone in one step");
        }

        check(w.StampProblem(bp.Turn(0), 2, 0, 3) == "Something is in the way.", "blueprint: refuses to overlap");
        check(w.StampProblem(bp.Turn(0), 30, 20, 30) == "It has nothing to stand on here.", "blueprint: refuses mid-air");
        // Next room over, sharing the wall between them.
        int wallsBefore = w.Walls.Count, own = bp.World.Walls.Count;
        check(w.Stamp(bp.Turn(0), 10, 0, 3) is { Count: 0 } && w.Walls.Count < wallsBefore + own
            && w.Walls.Count > wallsBefore, "blueprint: rooms side by side share a wall");

        var rect = w.NodesInRect(2, 3, 10, 9);
        check(rect.SetEquals(hut), "blueprint: a dragged rectangle copies the room inside it");

        // A square gable keeps its ridge direction when turned.
        var sq = new RoofDef { X1 = 4, Z1 = 4 };
        check(sq.AlongX && !sq.Turned(1, 0, 0, 0).AlongX && sq.Turned(2, 0, 0, 0).AlongX,
            "blueprint: a square gable roof turns too");
        foreach (string bad in new[] { "{}", "nope", "{\"format\":\"building-blueprint\",\"version\":1,\"mats\":[],\"size\":[1,1]}", "{\"format\":3}" })
        {
            bool threw = false;
            try { Blueprint.Parse(bad); } catch (FormatException) { threw = true; }
            check(threw, $"blueprint: rejects {bad}");
        }

        // The big fixture: whole building there and back in four turns.
        var tavern = BuildingExport.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "fixtures", "tavern.building.json"))).World;
        var all = Blueprint.Make(tavern, tavern.AllNodes().ToHashSet(), "Tavern")!;
        var sw = System.Diagnostics.Stopwatch.StartNew();
        var turned = all.Turn(1);
        check(turned.World.Cells.Count == tavern.Cells.Count && turned.World.Walls.Count == tavern.Walls.Count
            && turned.World.Decor.Count == tavern.Decor.Count && turned.World.Markers.Count == tavern.Markers.Count,
            $"blueprint: whole tavern turns without losing anything ({sw.ElapsedMilliseconds} ms)");
    }

    static void Ground(Action<bool, string> check)
    {
        var w = new BuildWorld();
        check(!w.Serialize().ContainsKey("terrain"), "terrain: untouched ground is not saved");
        string flat = Text(w);
        w.PlaceDecor(BuilderOps.DecorJson("barrel", new Vec3(0, 0, 0), 0));
        for (int i = 0; i < 10; i++) w.BrushTerrain(BrushOp.Raise, 0, 0, 5, 0.3);
        w.EndTerrainStroke();
        check(Near(w.Terrain.HeightAt(0, 0), 3, 1e-3) && w.Terrain.HeightAt(6, 0) == 0, "terrain: raises a hill");
        check(Near(w.Decor[0]!["pos"]!["y"]!.GetValue<double>(), 3, 1e-3), "terrain: a barrel on the ground rides up");
        w.BrushTerrain(BrushOp.Raise, 20, 20, 5, 1);
        w.EndTerrainStroke();
        check(w.Undo() && w.Terrain.HeightAt(20, 20) == 0 && w.Terrain.HeightAt(0, 0) > 2
            && w.Undo() && w.Terrain.IsLevel && w.Decor[0]!["pos"]!["y"]!.GetValue<double>() == 0
            && w.Redo() && w.Redo() && w.Terrain.HeightAt(20, 20) > 0,
            "terrain: each stroke is one undo step");
        w.BrushTerrain(BrushOp.Paint, -10, -10, 3, 1, layer: 4);
        w.EndTerrainStroke();
        var w2 = new BuildWorld();
        w2.Load((JsonObject)JsonNode.Parse(Text(w))!);
        check(Text(w2) == Text(w) && w2.Terrain.Layer.Contains((byte)4), "terrain: save and load");
        w.BrushTerrain(BrushOp.Raise, 40, 0, 6, 2);
        w.EndTerrainStroke();
        check(w.Terrain.HeightAt(40, 0) == 0 && w.Terrain.HeightAt(38, 0) > 0, "terrain: the rim stays put");

        // Buildings: grounded on a hill, and falling when it is dug away.
        var h = new BuildWorld();
        for (int i = 0; i < 4; i++) h.BrushTerrain(BrushOp.Raise, 0, 0, 8, 0.5);
        h.EndTerrainStroke();
        check(h.Place(new[] { NodeKey.Cell(0, 3, 0) }, "wood").Count == 0, "terrain: a block stands on the hill");
        int n = h.Cells.Count;
        for (int i = 0; i < 4; i++) h.BrushTerrain(BrushOp.Lower, 0, 0, 8, 0.5);
        check(h.EndTerrainStroke().Count == n && h.Cells.Count == 0 && h.Undo() && h.Cells.Count == n,
            "terrain: digging the ground away drops it, undo brings both back");

        // An open stroke never leaks into the next edit.
        h.BrushTerrain(BrushOp.Raise, 15, 0, 3, 1);
        h.Place(new[] { NodeKey.Cell(-20, 0, 0) }, "wood");
        check(h.Undo() && h.Terrain.HeightAt(15, 0) > 0 && h.Undo() && h.Terrain.HeightAt(15, 0) == 0,
            "terrain: an edit during a stroke is its own step");

        var keys = h.FoundationKeys(0, -4, 14, 4);
        int top = keys.Max(k => BuildWorld.UnK(k.Grid).y);
        bool level = Enumerable.Range(0, 14).All(x => Enumerable.Range(-4, 8).All(z =>
            h.Has(NodeKey.Cell(x, top, z)) || keys.Contains(NodeKey.Cell(x, top, z))));
        check(level && (top + 1) * 0.5 > h.Terrain.RangeOverCells(0, -4, 14, 4).max && h.Place(keys, "stone").Count == 0,
            "foundation: level top above the highest ground, and it stands");
        check(new BuildWorld().FoundationKeys(0, 0, 4, 4).Count == 16, "foundation: one course on flat ground");

        bool front = true;
        for (int i = 0; i < TerrainMesh.TilesPerSide(h.Terrain); i++)
            for (int j = 0; j < TerrainMesh.TilesPerSide(h.Terrain); j++)
                front &= GodotFront(TerrainMesh.BuildTile(h.Terrain, i, j));
        check(front, "terrain: triangles face up for Godot");
        check(TerrainMesh.BuildTile(new Terrain(), 0, 0).Triangles == 2, "terrain: a flat tile is two triangles");
        var pit = new BuildWorld();
        pit.DigCellar(8, 6, 20, 16, 6, "stone"); // up against the corner of the tile below, at (8, 8) m
        var beside = TerrainMesh.BuildTile(pit.Terrain, 2, 3);
        check(beside.Triangles == 2 && Enumerable.Range(0, 4).All(i => beside.Normals[i * 3 + 1] == 1),
            "terrain: a pit next door doesn't darken flat ground");
        var o = new Vec3(0, 10, 0);
        check(Near(h.Terrain.Raycast(o, new Vec3(0, -1, 0), 50)!.Value, 10 - h.Terrain.HeightAt(0, 0), 1e-3)
            && Near(new Terrain().Raycast(o, new Vec3(0, -1, 0), 50)!.Value, 10), "terrain: raycast");
        check(Terrain.FromJson(JsonNode.Parse("{\"size\":80,\"h\":[1]}")) is null, "terrain: rejects damaged data");
        var odd = new BuildWorld();
        odd.Load((JsonObject)JsonNode.Parse("{\"terrain\":{\"kind\":\"other\"}}")!);
        check(odd.Serialize()["terrain"]?["kind"]?.ToString() == "other", "terrain: an unknown kind is carried through");
        _ = flat;
    }

    static void Cellars(Action<bool, string> check)
    {
        var w = new BuildWorld();
        string empty = Text(w);
        check(w.DigCellar(0, 0, 10, 8, 6, "stone") is null, "cellar: dug");
        check(Near(w.Terrain.HeightAt(2.5, 2), -3.25) && w.Terrain.HeightAt(0, 2) == 0 && w.Terrain.HeightAt(5, 2) == 0
            && w.Has(NodeKey.Cell(0, -1, 0)) && !w.Has(NodeKey.Cell(4, -1, 4)) && w.Has(NodeKey.Cell(4, -7, 4)),
            "cellar: hole, walls and floor");
        // Every point where the ground slopes is inside a wall block.
        bool hidden = true;
        for (double x = 0.01; x < 5; x += 0.09)
            for (double z = 0.01; z < 4; z += 0.09)
                if (w.Terrain.HeightAt(x, z) is > -3 and var g)
                    hidden &= w.Has(NodeKey.Cell((int)(x * 2), (int)Math.Floor(g * 2 - 1e-9), (int)(z * 2)));
        check(hidden, "cellar: no soil shows inside");
        check(w.Place(BuilderOps.RoomKeys(0, 0, 10, 8, 0, 6, thin: true), "wood").Count == 0, "cellar: a house stands on it");

        var bp = Blueprint.Make(w, w.StructureAt(NodeKey.Wall(0, 1, 0, 0)), "House")!;
        check(bp.Ground == 7, "cellar: the blueprint knows its ground level");
        var t = Blueprint.Parse(bp.ToText()).Turn(1);
        check(w.Stamp(t, 20 - t.Fx0, -t.Ground, 20 - t.Fz0) is { Count: 0 } && w.Terrain.HeightAt(12, 12) < -3
            && w.Has(NodeKey.Cell(24, -7, 24)), "cellar: stamping digs a new one");
        while (w.CanUndo) w.Undo();
        check(Text(w) == empty, "cellar: undo fills everything back in");

        var weak = new BuildWorld();
        weak.Place(BuilderOps.RoomKeys(0, 0, 24, 24, 1, 4, thin: true), "plaster");
        string before = Text(weak);
        check(weak.DigCellar(0, 0, 24, 24, 6, "stone") is not null && Text(weak) == before && weak.Undo() && !weak.CanUndo,
            "cellar: refused when the floor above would fall, and nothing changes");
        check(weak.DigCellar(0, 0, 2, 9, 6, "stone") is not null && weak.DigCellar(70, 0, 90, 9, 6, "stone") is not null
            && weak.DigCellar(0, 0, 9, 9, 60, "stone") is not null, "cellar: too small, off the ground, too deep");
    }

    static void Roofs(Action<bool, string> check)
    {
        bool front = true, closed = true, rise = true;
        foreach (int pitch in RoofDef.Pitches)
            foreach (bool hip in new[] { false, true })
                foreach (var (sx, sz) in new[] { (8, 6), (5, 9), (6, 6) })
                    foreach (bool? ridge in new bool?[] { null, true, false })
                    {
                        var r = new RoofDef { Hip = hip, X1 = sx, Z1 = sz, Y = 3, Pitch = pitch, RidgeAlongX = ridge };
                        var m = RoofDef.Mesh(new[] { r });
                        front &= GodotFront(m);
                        double top = 0;
                        for (int i = 1; i < m.Vertices.Length; i += 3) top = Math.Max(top, m.Vertices[i]);
                        rise &= Math.Abs(top - 3 - r.Rise) < 0.05;
                        // Signed volume of a closed clockwise solid is minus its volume.
                        // The ridge cap is left out: it is open where it meets the roof.
                        double v = 0;
                        int cap = BuilderCatalog.TileIndex("wood_dark");
                        Vec3 At(int i) => new(m.Vertices[i * 3], m.Vertices[i * 3 + 1], m.Vertices[i * 3 + 2]);
                        for (int i = 0; i < m.Indices.Length; i += 3)
                        {
                            if ((int)m.Uvs[m.Indices[i] * 2] == cap) continue;
                            Vec3 a = At(m.Indices[i]), b = At(m.Indices[i + 1]), c = At(m.Indices[i + 2]);
                            v -= (a.X * (b.Y * c.Z - b.Z * c.Y) + a.Y * (b.Z * c.X - b.X * c.Z) + a.Z * (b.X * c.Y - b.Y * c.X)) / 6;
                        }
                        double w0 = r.B - r.A, d0 = r.D - r.C, s = Math.Min(w0, d0), l = Math.Max(w0, d0);
                        double want = hip ? s * r.Rise * (3 * l - s) / 6 : w0 * d0 * r.Rise / 2;
                        closed &= Math.Abs(v - want) < 0.001;
                    }
        check(front, "roof: every face is Godot's front side");
        check(rise, "roof: rise follows the pitch");
        check(closed, "roof: closed solid of the right volume");

        var h = new BuildWorld();
        h.Place(BuilderOps.RoomKeys(0, 0, 16, 12, 1, 6, thin: true), "plaster");
        for (int x = 1; x < 8; x += 2) h.PlacePiece("roof45", "thatch", new Vec3(x, 4.5, 5), Math.PI);
        int tiles = h.Pieces.Count;
        var keys = h.StructureAt(NodeKey.Cell(1, 0, 1));
        var gable = h.RoofOver(keys, false, 45, "brick")!;
        check(gable is { X0: 0, Z0: 0, X1: 8, Z1: 6, Y: 3.5 } && gable.WallColor == Catalog.Materials["plaster"].Color,
            "roof: sits on the wall tops and takes the wall colour");
        check(tiles == 4 && h.PlaceRoof(gable) == 4 && h.Pieces.Count == 0, "roof: replaces the roof tiles");
        h.PlaceRoof(gable with { Hip = true });
        check(h.RoofDefs().Single().Hip, "roof: a second roof replaces the first");
        check(h.Undo() && !h.RoofDefs().Single().Hip && h.Pieces.Count == 0
            && h.Undo() && !h.RoofDefs().Any() && h.Pieces.Count == 4 && h.Redo() && h.Redo(),
            "roof: two roof changes in a row undo one at a time");
        check(h.PaintRoof(0, "#123456") && h.RoofDefs().Single().Color == "#123456" && h.Undo()
            && h.RemoveRoof(0) && !h.RoofDefs().Any() && h.Undo() && h.RoofDefs().Any(), "roof: paint and remove");
        var w2 = new BuildWorld();
        w2.Load((JsonObject)JsonNode.Parse(Text(h))!);
        check(w2.RoofDefs().Single() == h.RoofDefs().Single(), "roof: save and load");
        // A record straight from the web version.
        var js = RoofDef.FromJson(JsonNode.Parse("{\"kind\":\"gable\",\"x0\":-4,\"z0\":-3,\"x1\":4,\"z1\":3,\"y\":3,\"pitch\":60,\"overhang\":0.3,\"color\":\"#9c5a44\"}"));
        check(js is { Pitch: 60, AlongX: true } && RoofDef.FromJson(JsonNode.Parse("{\"kind\":\"gable\"}")) is null,
            "roof: reads web records, skips broken ones");
        check(Near(js!.Raycast(new Vec3(1, 20, 0.5), new Vec3(0, -1, 0), 100)!.Value, 20 - js.TopAt(1, 0.5)!.Value, 1e-3)
            && js.Raycast(new Vec3(9, 20, 0), new Vec3(0, -1, 0), 100) is null, "roof: raycast");
    }

    static void Exports(Action<bool, string> check)
    {
        var data = new BuildingFileData { Name = "Hut" };
        data.World.Place(BuilderOps.RoomKeys(0, 0, 12, 8, 1, 5, thin: true), "wood");
        data.World.PlaceRoof(data.World.RoofOver(data.World.AllNodes(), true, 45, "thatch")!);
        data.World.BrushTerrain(BrushOp.Raise, 20, 0, 4, 1);
        data.World.EndTerrainStroke();
        int cells = data.World.Cells.Count;
        foreach (var target in new[] { ExportTarget.Delver, ExportTarget.IronSparrow })
        {
            var file = BuildingExport.ToBuildingFile(data, target);
            var rows = (JsonArray)file["world"]!["cells"]!;
            var shell = rows.Where(r => r!.AsArray().Count > 5).Select(r => r!.AsArray()).ToList();
            double top = shell.Max(r => (r[1]!.GetValue<int>() + 1) * 0.5);
            check(shell.Count > 50 && shell.Min(r => r[1]!.GetValue<int>()) == 6
                && Math.Abs(top - 3 - data.World.RoofDefs().Single().Rise) <= 0.5
                && rows.Count == cells + shell.Count, $"export: {target} gets the roof as blocks");
            check(file["roofs"] is JsonArray { Count: 1 } && file["world"]!["terrain"] is null,
                $"export: {target} keeps the smooth record and drops the ground");
            var back = BuildingExport.Parse(file.ToJsonString());
            check(back.World.Cells.Count == cells && back.World.RoofDefs().Count() == 1
                && back.World.StructureAt(NodeKey.Cell(1, 0, 1)).Count > 0, $"export: {target} file opens without the blocks");
            back.World.RemoveRoof(0);
            check(BuildingExport.ToBuildingFile(back, target)["roofs"] is null, $"export: {target} forgets a removed roof");
        }
    }
}
