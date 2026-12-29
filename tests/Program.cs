// Slice-1 tests: round-trip the two Artheria: Delver fixtures and exercise
// support/collapse/undo/export validation. Plain console asserts, no test
// framework dependency. Exit code 0 = all pass.
// Fixtures copied from Artheria-Delver demo/buildings/ (2026-12-26).
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;

int pass = 0, fail = 0;
void Check(bool ok, string name)
{
    if (ok) { pass++; Console.WriteLine($"PASS {name}"); }
    else { fail++; Console.WriteLine($"FAIL {name}"); }
}

// Semantic JSON equality: object key order ignored, array order significant,
// numbers compared by value. (Field order in our export matches the JS
// writer, but cell/wall iteration order is dictionary order, so byte
// equality is not claimed.)
bool JsonEqual(JsonNode? a, JsonNode? b)
{
    if (a is null || b is null) return a is null && b is null;
    if (a is JsonObject oa && b is JsonObject ob)
        return oa.Count == ob.Count && oa.All(kv => ob.TryGetPropertyValue(kv.Key, out var v) && JsonEqual(kv.Value, v));
    if (a is JsonArray aa && b is JsonArray ab)
    {
        if (aa.Count != ab.Count) return false;
        // cells/walls/pieces arrays: order-insensitive via sorted text
        var sa = aa.Select(n => n?.ToJsonString() ?? "null").OrderBy(s => s).ToList();
        var sb = ab.Select(n => n?.ToJsonString() ?? "null").OrderBy(s => s).ToList();
        if (sa.SequenceEqual(sb)) return true;
        return aa.Zip(ab).All(p => JsonEqual(p.First, p.Second));
    }
    if (a is JsonValue va && b is JsonValue vb)
    {
        if (va.TryGetValue<double>(out var da) && vb.TryGetValue<double>(out var db))
            return Math.Abs(da - db) < 1e-9;
        return va.ToJsonString() == vb.ToJsonString();
    }
    return false;
}

string fixtureDir = Path.Combine(AppContext.BaseDirectory, "fixtures");
foreach (var file in new[] { "parkour-yard.building.json", "tavern.building.json" })
{
    string json = File.ReadAllText(Path.Combine(fixtureDir, file));
    var original = JsonNode.Parse(json);
    var data = BuildingExport.Parse(json);
    Check(data.World.Cells.Count > 0, $"{file}: loads cells ({data.World.Cells.Count})");
    foreach (var target in new[] { ExportTarget.Delver, ExportTarget.IronSparrow })
    {
        var exported = BuildingExport.ToBuildingFile(data, target);
        // Derived "stations" is a new field old fixtures lack; compare the
        // rest semantic-equal and check stations separately below.
        (exported["world"] as JsonObject)?.Remove("stations");
        Check(JsonEqual(original, exported), $"{file}: round-trip semantic-equal for {target}");
    }
    // Re-parse the export and re-export: stable fixed point.
    var again = BuildingExport.Parse(BuildingExport.ExportJson(data, ExportTarget.Delver));
    var againFile = BuildingExport.ToBuildingFile(again, ExportTarget.Delver);
    (againFile["world"] as JsonObject)?.Remove("stations");
    Check(JsonEqual(original, againFile), $"{file}: second round-trip stable");
}

// Support + collapse: grounded column stands, floating block falls.
{
    var w = new BuildWorld();
    var col = Enumerable.Range(0, 6).Select(y => NodeKey.Cell(0, y, 0)).ToList();
    var collapsed = w.Place(col, "wood");
    Check(collapsed.Count == 0 && w.Cells.Count == 6, "support: grounded column stands");
    Check(w.Ratio(NodeKey.Cell(0, 0, 0)) == 1, "support: grounded ratio 1");
    var fell = w.Place(new[] { NodeKey.Cell(10, 10, 10) }, "wood");
    Check(fell.Count == 1 && !w.Has(NodeKey.Cell(10, 10, 10)), "collapse: floating block falls");
    // JS undo semantics: one record per edit, undo returns to the pre-edit
    // state (block never placed), redo reapplies place+collapse.
    Check(w.Undo() && !w.Has(NodeKey.Cell(10, 10, 10)) && w.Cells.Count == 6, "undo: back to pre-place state");
    Check(w.Redo() && !w.Has(NodeKey.Cell(10, 10, 10)), "redo: collapse reapplied");
    w.Carve(new[] { NodeKey.Cell(0, 0, 0) });
    Check(w.Cells.Count == 0, $"collapse: carving base drops whole column (left {w.Cells.Count})");
    Check(w.Undo() && w.Cells.Count == 6, "undo: carve + collapse restored as one step");
}

// Edge walls + pieces survive serialize/load.
{
    var w = new BuildWorld();
    w.Place(new[] { NodeKey.Wall(0, 0, 0, 0), NodeKey.Wall(0, 1, 0, 0), NodeKey.Cell(0, 0, 0) }, "plaster");
    int pid = w.PlacePiece("beam", "wood", new Vec3(0.5, 0.1, 0.5));
    Check(pid > 0 && w.Pieces.Count == 1, "pieces: grounded beam placed");
    var w2 = new BuildWorld();
    w2.Load(w.Serialize());
    Check(w2.Walls.Count == 2 && w2.Cells.Count == 1 && w2.Pieces.Count == 1,
        "serialize/load: walls+cells+pieces preserved");
    Check(JsonEqual(w.Serialize(), w2.Serialize()), "serialize/load: semantic-equal");
}

// Export validation + metadata.
{
    var data = new BuildingFileData { Name = "Test hut", Front = "-z", Vines = 2, Districts = new() { "residential" } };
    data.World.Place(new[] { NodeKey.Cell(0, 0, 0) }, "stone");
    var file = BuildingExport.ToBuildingFile(data, ExportTarget.IronSparrow);
    Check(file["format"]!.GetValue<string>() == "iron-sparrow-building"
          && file["districts"] is JsonArray && file["vines"]!.GetValue<double>() == 2,
        "export: Iron Sparrow metadata written");
    Check(BuildingExport.BuildingFileName("Burgh tenement") == "burgh-tenement.building.json",
        "export: file name slug");
    bool threw = false;
    try { BuildingExport.ToBuildingFile(new BuildingFileData { Name = "x" }, ExportTarget.Delver); }
    catch (InvalidOperationException) { threw = true; }
    Check(threw, "export: empty world rejected");
    threw = false;
    try
    {
        var bad = new BuildingFileData { Name = "x", Districts = new() { "nowhere" } };
        bad.World.Place(new[] { NodeKey.Cell(0, 0, 0) }, "stone");
        BuildingExport.ToBuildingFile(bad, ExportTarget.IronSparrow);
    }
    catch (InvalidOperationException) { threw = true; }
    Check(threw, "export: unknown district rejected");
}

// Bare build-world save parses (Delver reader accepts it too).
{
    var w = new BuildWorld();
    w.Place(new[] { NodeKey.Cell(0, 0, 0) }, "brick");
    var data = BuildingExport.Parse(w.Serialize().ToJsonString());
    Check(data.World.Cells.Count == 1, "parse: bare build-world save");
}


// ---- slice 2: builder ops ----
{
    var w = new BuildWorld();
    var run = BuilderOps.WallRunKeys(0, 0, 6, 0, 0, 6, thin: true);
    Check(run.Count == 36 && run.All(k => k.IsWall), "builder: thin wall run 3m x 3m = 36 edge walls");
    w.Place(run, "plaster");
    Check(w.Walls.Count == 36, "builder: wall run placed, nothing collapsed");
    var room = BuilderOps.RoomKeys(10, 10, 18, 16, 1, 6, thin: true);
    w.Place(room, "wood");
    Check(w.Cells.Count == 48, $"builder: room floor layer 8x6 cells (got {w.Cells.Count})");
    var stamp = BuilderOps.StampKeys(BuilderCatalog.Stamps["stairsStamp"], 30, 0, 30, 1);
    Check(stamp.Count == 40, $"builder: rotated stairs stamp cells (got {stamp.Count})");
    Check(BuilderOps.Cost(w) > 0, $"builder: cost readout positive ({BuilderOps.Cost(w)})");
    Check(!BuilderOps.PlacementValid(w, new[] { NodeKey.Cell(10, 0, 10) }),
        "builder: ghost invalid on occupied cell");
    Check(BuilderOps.PlacementValid(w, new[] { NodeKey.Cell(40, 0, 40) }),
        "builder: ghost valid on ground");
    Check(!BuilderOps.PlacementValid(w, new[] { NodeKey.Cell(40, 9, 40) }),
        "builder: ghost invalid floating");

    int decorId = w.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(7, 0.5, 6.5), 0));
    Check(w.Decor.Count == 1 && decorId > 0, "builder: decor placed with id");
    Check(w.Undo() && w.Decor.Count == 0, "builder: decor undo");
    Check(w.Redo() && w.Decor.Count == 1, "builder: decor redo");
    Check(w.RemoveDecor(decorId) && w.Decor.Count == 0, "builder: decor removed");

    w.Paint(new[] { NodeKey.Wall(0, 0, 0, 0) }, "#ff0000");
    Check(w.Walls[BuildWorld.EK(0, 0, 0, 0)].Paint0?.GetValue<string>() == "#ff0000",
        "builder: paint applied");
    w.Undo();
    Check(w.Walls[BuildWorld.EK(0, 0, 0, 0)].Paint0 is null, "builder: paint undo");
}

// ---- slice 2: chunked mesh builder + perf budget ----
foreach (var file in new[] { "parkour-yard.building.json", "tavern.building.json" })
{
    var data = BuildingExport.Parse(File.ReadAllText(Path.Combine(fixtureDir, file)));
    // warm + timed build
    _ = MeshBuilder.BuildAll(data.World);
    var sw = System.Diagnostics.Stopwatch.StartNew();
    var chunks = MeshBuilder.BuildAll(data.World);
    sw.Stop();
    long tris = chunks.Values.Sum(m => (long)m.Triangles);
    Console.WriteLine($"PERF {file}: chunks={chunks.Count} tris={tris} buildMs={sw.Elapsed.TotalMilliseconds:F1}");
    Check(chunks.Count <= 8, $"mesh: {file} chunk draw calls <= 8 (got {chunks.Count})");
    Check(tris > 0 && tris < 120_000, $"mesh: {file} tris sane ({tris})");
    Check(sw.Elapsed.TotalMilliseconds < 250,
        $"mesh: {file} full build under 250 ms ({sw.Elapsed.TotalMilliseconds:F1})");
    // single dirty-chunk rebuild (the per-edit cost)
    double worstMs = 0; int worstTris = 0;
    foreach (var chunkKey in chunks.Keys)
    {
        sw.Restart();
        var rebuilt = MeshBuilder.BuildChunk(data.World, chunkKey);
        sw.Stop();
        if (sw.Elapsed.TotalMilliseconds > worstMs)
        { worstMs = sw.Elapsed.TotalMilliseconds; worstTris = rebuilt.Triangles; }
    }
    Console.WriteLine($"PERF {file}: worst dirty-chunk rebuild tris={worstTris} ms={worstMs:F2}");
    Check(worstMs < 50,
        $"mesh: {file} worst dirty-chunk rebuild under 50 ms ({worstMs:F2})");
    // walls-down hides upper structure
    var down = MeshBuilder.BuildAll(data.World, hideAboveY: 1.5);
    long downTris = down.Values.Sum(m => (long)m.Triangles);
    Check(downTris < tris, $"mesh: {file} walls-down fewer tris ({downTris} < {tris})");
    // every vertex has colour + tile uv
    var m0 = chunks.Values.First();
    Check(m0.Colors.Length == m0.Vertices.Length && m0.Uvs.Length == m0.Vertices.Length / 3 * 2,
        $"mesh: {file} vertex colour + tile uv present");
}


// ---- rotation slice: 15-degree steps, roof30, climbable tags ----
{
    // Round-trip pitch/roll steps + yaw.
    var w = new BuildWorld();
    w.Place(new[] { NodeKey.Cell(0, 0, 0), NodeKey.Cell(1, 0, 0) }, "stone");
    int pid = w.PlacePiece("roof30", "thatch", new Vec3(0.5, 1.2, 0.5),
        yaw: 3 * Math.PI / 12, pitchSteps: 4, rollSteps: -2);
    Check(pid > 0, "rotation: tilted roof30 placed");
    var w2 = new BuildWorld();
    w2.Load(w.Serialize());
    var rp = w2.Pieces.Values.First();
    Check(rp.PitchSteps == 4 && rp.RollSteps == -2
          && Math.Abs(rp.Yaw - 3 * Math.PI / 12) < 1e-4,
        $"rotation: pitch/roll/yaw round-trip ({rp.PitchSteps},{rp.RollSteps})");
    Check(JsonEqual(w.Serialize(), w2.Serialize()), "rotation: serialize stable");

    // Old-format piece (7 fields) loads 0/0; roof26 aliases to roof30.
    var old = JsonNode.Parse("{\"format\":\"build-world\",\"version\":3,\"cell\":0.5,\"thin\":0.15,\"mats\":[\"wood\",\"core\",\"stone\",\"brick\",\"plaster\",\"thatch\",\"marble\",\"iron\"],\"cells\":[],\"walls\":[],\"pieces\":[[1,\"roof26\",5,0,2,0,0],[2,\"beam\",0,0,0.1,3,0]],\"decor\":[],\"markers\":[]}")!.AsObject();
    var w3 = new BuildWorld();
    w3.Load(old);
    Check(w3.Pieces.Count == 2 && w3.Pieces[1].DefId == "roof30"
          && w3.Pieces[1].PitchSteps == 0 && w3.Pieces[1].RollSteps == 0,
        "rotation: old-format loads 0/0, roof26 -> roof30");

    // Roof30 numbers: pitch -30 deg, run 2 m, rise 2*tan30, slope 2/cos30.
    var roof = Catalog.Pieces["roof30"];
    Check(Math.Abs(roof.Pitch + Math.PI / 6) < 1e-12
          && Math.Abs(roof.Sz - 2 / Math.Cos(Math.PI / 6)) < 1e-12
          && Math.Abs(Math.Sin(-roof.Pitch) * roof.Sz - 2 * Math.Tan(Math.PI / 6)) < 1e-9,
        $"roof30: pitch/rise/slope ({roof.Sz:F3} m slope)");

    // AABB vs hand-computed: beam 2x0.2x0.2 at origin.
    (Vec3 min, Vec3 max) Aabb(int pitch, int roll, string def = "beam") => new BuildWorld().PieceAabb(
        new PieceNode { DefId = def, Mat = "wood", Pos = new Vec3(0, 0, 0),
                        PitchSteps = pitch, RollSteps = roll });
    var a15 = Aabb(0, 1); // roll 15 deg about z: x extent = 2cos15+0.2sin15
    Check(Math.Abs((a15.max.X - a15.min.X) - (2 * Math.Cos(Math.PI / 12) + 0.2 * Math.Sin(Math.PI / 12))) < 1e-9
          && Math.Abs((a15.max.Y - a15.min.Y) - (2 * Math.Sin(Math.PI / 12) + 0.2 * Math.Cos(Math.PI / 12))) < 1e-9,
        "rotation: AABB roll 15 deg");
    var a45 = Aabb(3, 0, "wall"); // wall 2x2x0.2 pitch 45: y/z extent (2+0.2)cos45
    double e45 = (2 + 0.2) * Math.Cos(Math.PI / 4);
    Check(Math.Abs((a45.max.Y - a45.min.Y) - e45) < 1e-9
          && Math.Abs((a45.max.Z - a45.min.Z) - e45) < 1e-9,
        "rotation: AABB pitch 45 deg");
    var a90 = Aabb(6, 0, "wall"); // wall pitch 90: height now along z
    Check(Math.Abs((a90.max.Y - a90.min.Y) - 0.2) < 1e-9
          && Math.Abs((a90.max.Z - a90.min.Z) - 2) < 1e-9
          && Math.Abs((a90.max.X - a90.min.X) - 2) < 1e-9,
        "rotation: AABB pitch 90 deg");
    var flip = Aabb(12, 0); // flip 180 == unrotated extents
    var flat = Aabb(0, 0);
    Check(Math.Abs(flip.max.Y - flat.max.Y) < 1e-9 && Math.Abs(flip.max.Z - flat.max.Z) < 1e-9,
        "rotation: flip 180 extents match flat");

    // Climbable tags + grip exported per piece; untagged pieces stay 7 fields.
    var w4 = new BuildWorld();
    w4.PlacePiece("climbPole", "iron", new Vec3(0, 1.5, 0));
    w4.PlacePiece("pipe", "iron", new Vec3(2, 2, 0), rollSteps: 6); // pipe length is +x: roll 90 stands it up
    w4.PlacePiece("beam", "wood", new Vec3(0, 0.1, 4));
    var rows = w4.Serialize()["pieces"]!.AsArray()
        .Select(n => n!.AsArray()).ToList();
    var poleRow = rows.First(r => r[1]!.GetValue<string>() == "climbPole");
    var pipeRow = rows.First(r => r[1]!.GetValue<string>() == "pipe");
    var beamRow = rows.First(r => r[1]!.GetValue<string>() == "beam");
    Check(poleRow.Count == 10
          && poleRow[9]!["tags"]![0]!.GetValue<string>() == "climbable"
          && Math.Abs(poleRow[9]!["grip"]!.GetValue<double>() - 0.04) < 1e-12,
        "tags: climbPole exports climbable + grip 0.04");
    Check(pipeRow[8]!.GetValue<int>() == 6
          && pipeRow[9]!["tags"]![0]!.GetValue<string>() == "climbable",
        "tags: vertical pipe exports climbable + roll steps");
    Check(beamRow.Count == 7, "tags: untagged flat piece stays 7 fields");
    var data = new BuildingFileData { Name = "Tags", World = w4 };
    Check(BuildingExport.ExportJson(data, ExportTarget.Delver).Contains("climbable"),
        "tags: present in Delver building export");
}

// ---- furniture stations + segment clock ----
{
    var w = new BuildWorld();
    w.Place(new[] { NodeKey.Cell(0, 0, 0) }, "wood"); // export needs structure
    w.PlaceDecor(BuilderOps.DecorJson("bed", new Vec3(2, 0.5, -1), 0));
    w.PlaceDecor(BuilderOps.DecorJson("stove", new Vec3(-3, 0.5, 0), Math.PI / 2));
    w.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(0, 0.5, 1), 0));
    w.PlaceDecor(BuilderOps.DecorJson("storageShelf", new Vec3(3, 0.5, 2), Math.PI));
    w.PlaceDecor(BuilderOps.DecorJson("chair", new Vec3(0, 0.5, 2), 0)); // no station
    var st = Stations.Derive(w);
    Check(st.Count == 4, $"stations: 4 derived from decor (got {st.Count})");
    Check(st.Select(s => s.Tag).OrderBy(t => t)
            .SequenceEqual(new[] { "cook", "eat", "sleep", "storage" }),
        "stations: tags sleep/cook/eat/storage");
    // Approach point at 4 yaws (offset 1: yaw0 +z, pi/2 +x, pi -z, 3pi/2 -x).
    var o = new Vec3(0, 0, 0);
    bool Approx(Vec3 a, double x, double z) =>
        Math.Abs(a.X - x) < 1e-9 && Math.Abs(a.Z - z) < 1e-9;
    Check(Approx(Stations.ApproachPoint(o, 0, 1), 0, 1)
          && Approx(Stations.ApproachPoint(o, Math.PI / 2, 1), 1, 0)
          && Approx(Stations.ApproachPoint(o, Math.PI, 1), 0, -1)
          && Approx(Stations.ApproachPoint(o, 3 * Math.PI / 2, 1), -1, 0),
        "stations: approach point at 4 yaws");
    var stove = st.First(s => s.Tag == "cook");
    Check(stove.IsOpen(0) && stove.IsOpen(6) && !stove.IsOpen(3) && !stove.IsOpen(8),
        "stations: stove open day 0/6, closed day 3 / night");
    Check(st.First(s => s.Tag == "sleep").IsOpen(8)
          && !st.First(s => s.Tag == "sleep").IsOpen(0),
        "stations: bed open night, closed day");
    Check(Stations.NearestOpen(st, "cook", 0, o)?.DecorType == "stove"
          && Stations.NearestOpen(st, "cook", 3, o) is null
          && Stations.NearestOpen(st, "sleep", 0, o) is null,
        "stations: nearest-open respects tag + segment");
    var (present, missing, maintainable) = Stations.Completeness(st);
    Check(maintainable && present.Count == 4 && missing.Count == 0,
        "stations: completeness maintainable with all 4");
    var w2 = new BuildWorld();
    w2.PlaceDecor(BuilderOps.DecorJson("bed", new Vec3(0, 0, 0), 0));
    var c2 = Stations.Completeness(Stations.Derive(w2));
    Check(!c2.maintainable && c2.missing.SequenceEqual(new[] { "cook", "eat", "storage" }),
        "stations: completeness lists missing tags");
    // Pawn segment table.
    Check(Stations.PawnTagForSegment(0) == "cook" && Stations.PawnTagForSegment(1) == "eat"
          && Stations.PawnTagForSegment(3) == "storage" && Stations.PawnTagForSegment(7) == "eat"
          && Stations.PawnTagForSegment(8) == "sleep" && Stations.PawnTagForSegment(15) == "sleep"
          && Stations.PawnTagForSegment(16) == "cook",
        "stations: pawn segment table wraps at 16");
    // Save/load round-trip: stations exported, re-derived identically.
    var save = w.Serialize();
    Check(save["stations"] is JsonArray sa && sa.Count == 4
          && sa[0]!["tag"] is not null && sa[0]!["approach"] is not null
          && sa[0]!["open"] is JsonArray,
        "stations: exported in save with tag/approach/open");
    var w3 = new BuildWorld();
    w3.Load(save);
    Check(JsonEqual(save, w3.Serialize()), "stations: save/load round-trip stable");
    var data = new BuildingFileData { Name = "Stations", World = w };
    Check(BuildingExport.ExportJson(data, ExportTarget.Delver).Contains("\"stations\""),
        "stations: present in Delver building export");
    // New defs are data rows in the Furnish catalog.
    Check(BuilderCatalog.Decor["stove"].Station == "cook"
          && BuilderCatalog.Decor["storageShelf"].Station == "storage"
          && BuilderCatalog.Decor["table"].Name == "Dining table",
        "stations: stove/storageShelf defs, table renamed Dining table");
}


// ---- winding regression: every triangle is clockwise seen from outside, Godot's
// front side. So cross(b-a, c-a) points against the stored outward normal.
// Counter-clockwise loses the near faces and turns collision inside out. ----
{
    bool Outward(MeshData m)
    {
        for (int i = 0; i < m.Indices.Length; i += 3)
        {
            double[] P(int idx) => new[]
            {
                (double)m.Vertices[idx * 3], m.Vertices[idx * 3 + 1],
                m.Vertices[idx * 3 + 2],
            };
            var a = P(m.Indices[i]); var b = P(m.Indices[i + 1]); var c = P(m.Indices[i + 2]);
            double[] u = { b[0] - a[0], b[1] - a[1], b[2] - a[2] };
            double[] v = { c[0] - a[0], c[1] - a[1], c[2] - a[2] };
            double[] cr = { u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2],
                            u[0] * v[1] - u[1] * v[0] };
            int n0 = m.Indices[i] * 3;
            double dot = cr[0] * m.Normals[n0] + cr[1] * m.Normals[n0 + 1]
                         + cr[2] * m.Normals[n0 + 2];
            if (dot >= 0) return false;
        }
        return m.Triangles > 0;
    }
    var wc = new BuildWorld();
    wc.Place(new[] { NodeKey.Cell(0, 0, 0) }, "stone");
    var cellMesh = MeshBuilder.BuildAll(wc).Values.First();
    Check(cellMesh.Triangles == 12 && Outward(cellMesh),
        $"winding: isolated cell 6 faces outward ({cellMesh.Triangles} tris)");
    // Independent of the stored normals: a closed clockwise solid has a
    // negative signed volume, so a 0.5 m cell must measure -0.125.
    double volume = 0;
    for (int i = 0; i < cellMesh.Indices.Length; i += 3)
    {
        double X(int k, int axis) => cellMesh.Vertices[cellMesh.Indices[i + k] * 3 + axis];
        volume += (X(0, 0) * (X(1, 1) * X(2, 2) - X(1, 2) * X(2, 1))
                 + X(0, 1) * (X(1, 2) * X(2, 0) - X(1, 0) * X(2, 2))
                 + X(0, 2) * (X(1, 0) * X(2, 1) - X(1, 1) * X(2, 0))) / 6;
    }
    Check(Math.Abs(volume + 0.125) < 1e-9, $"winding: cell is a clockwise solid ({volume:F3})");
    var ww = new BuildWorld();
    ww.Place(new[] { NodeKey.Wall(0, 0, 0, 0) }, "plaster");
    Check(Outward(MeshBuilder.BuildAll(ww).Values.First()),
        "winding: edge-wall box outward");
    var wp = new BuildWorld();
    wp.PlacePiece("roof45", "thatch", new Vec3(0, 1, 0), 0.4, pitchSteps: 1, rollSteps: 1);
    Check(Outward(MeshBuilder.BuildAll(wp).Values.First()),
        "winding: rotated piece outward");
    var wd = new BuildWorld();
    wd.Place(new[] { NodeKey.Cell(0, 0, 0) }, "wood");
    wd.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(3, 0, 3), 0));
    Check(MeshBuilder.BuildAll(wd).Values.All(Outward),
        "winding: decor box outward");
}


// ---- gables + roof kit + openings ----
{
    // Gable numbers: rise = span/2 * tan(pitch), matching roof pitch.
    var g30 = Catalog.Pieces["gable30"];
    var g45 = Catalog.Pieces["gable45"];
    Check(Math.Abs(g30.Sy - 2 * Math.Tan(Math.PI / 6)) < 1e-12
          && Math.Abs(g45.Sy - 2) < 1e-12
          && Math.Abs(Catalog.Pieces["gable45Wide"].Sy - 4) < 1e-12
          && Catalog.Pieces["gable30Block"].Sz == 0.5,
        $"gable: rise span/2*tan(pitch) (30:{g30.Sy:F3} 45:{g45.Sy:F3})");
    // Every kit shape emits triangles that are clockwise from outside.
    foreach (string id in new[]
             {
                 "gable30", "gable45Wide", "ridge30", "ridge45", "hip30",
                 "hip45", "valley30", "valley45", "eave30", "eave45",
                 "doorFrame", "windowFrame",
             })
    {
        var w = new BuildWorld();
        w.Place(BuilderOps.RoomKeys(-8, -8, 8, 8, 0, 1, thin: false), "stone");
        var probe = new PieceNode { DefId = id, Mat = "thatch", Pos = new Vec3(0, 0, 0), Yaw = 0.3 };
        double restY = -w.PieceAabb(probe).min.Y; // floor top y=0
        int pid = w.PlacePiece(id, "thatch", new Vec3(0, restY, 0), 0.3);
        var mesh = MeshBuilder.BuildAll(w).Values.First();
        bool outward = true;
        for (int i = 0; i < mesh.Indices.Length && outward; i += 3)
        {
            double[] P(int idx) => new[]
            {
                (double)mesh.Vertices[idx * 3], mesh.Vertices[idx * 3 + 1],
                mesh.Vertices[idx * 3 + 2],
            };
            var a = P(mesh.Indices[i]); var b = P(mesh.Indices[i + 1]);
            var c = P(mesh.Indices[i + 2]);
            double[] u = { b[0] - a[0], b[1] - a[1], b[2] - a[2] };
            double[] v = { c[0] - a[0], c[1] - a[1], c[2] - a[2] };
            double[] cr = { u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2],
                            u[0] * v[1] - u[1] * v[0] };
            int n0 = mesh.Indices[i] * 3;
            if (cr[0] * mesh.Normals[n0] + cr[1] * mesh.Normals[n0 + 1]
                + cr[2] * mesh.Normals[n0 + 2] >= 0) outward = false;
        }
        Check(pid > 0 && outward, $"roofkit: {id} placed pid={pid} outward={outward} tris={mesh.Triangles}");
    }
    // Gable peak height in world: base at wall top, peak = base + rise.
    var wg = new BuildWorld();
    wg.Place(BuilderOps.RoomKeys(-8, -8, 8, 8, 1, 6, thin: true), "plaster");
    int gid = wg.PlacePiece("gable45Wide", "plaster",
        new Vec3(4, 5.5, 0), Math.PI / 2);
    double maxY = 0;
    foreach (var gmesh in MeshBuilder.BuildAll(wg).Values)
        for (int i = 1; i < gmesh.Vertices.Length; i += 3)
            maxY = Math.Max(maxY, gmesh.Vertices[i]);
    Check(gid > 0 && Math.Abs(maxY - 7.5) < 0.01,
        $"gable: wide45 peak at wallTop+rise=7.5 (got {maxY:F2})");
    // Export meta carries shape+size+tags; save/load round-trips.
    var save = wg.Serialize();
    var row = save["pieces"]!.AsArray().Select(n => n!.AsArray())
        .First(r => r[1]!.GetValue<string>() == "gable45Wide");
    Check(row.Count == 10 && row[9]!["shape"]!.GetValue<string>() == "gable"
          && row[9]!["tags"]![0]!.GetValue<string>() == "gable",
        "gable: export meta shape/tags present");
    var wg2 = new BuildWorld();
    wg2.Load(save);
    Check(JsonEqual(save, wg2.Serialize()), "gable: save/load round-trip stable");
    var data = new BuildingFileData { Name = "Gable", World = wg };
    Check(BuildingExport.ExportJson(data, ExportTarget.Delver).Contains("gable45Wide")
          && BuildingExport.ExportJson(data, ExportTarget.IronSparrow).Contains("gable45Wide"),
        "gable: present in both export targets");
}

// ---- face texture: every element type carries its material tile ----
// UV.x = Delta atlas tile index, UV.y = that tile's luminance. A wrong
// index/lum here is a face sampling the wrong (or flat) atlas tile.
{
    bool TilesOk(MeshData m, int tile) =>
        m.Uvs.Length > 0 && Enumerable.Range(0, m.Uvs.Length / 2).All(i =>
            m.Uvs[i * 2] == tile
            && Math.Abs(m.Uvs[i * 2 + 1] - BuilderCatalog.TileLum[tile]) < 1e-6);
    int plaster = BuilderCatalog.TileIndex("plaster");
    int thatch = BuilderCatalog.TileIndex("thatch");
    int planks = BuilderCatalog.TileIndex("wood_planks");
    var wc2 = new BuildWorld();
    wc2.Place(new[] { NodeKey.Cell(0, 0, 0) }, "plaster");
    Check(TilesOk(MeshBuilder.BuildAll(wc2).Values.First(), plaster),
        "texture: cell carries plaster tile+lum");
    var ww2 = new BuildWorld();
    ww2.Place(new[] { NodeKey.Wall(0, 0, 0, 0) }, "plaster");
    Check(TilesOk(MeshBuilder.BuildAll(ww2).Values.First(), plaster),
        "texture: edge wall carries plaster tile+lum");
    foreach ((string id, string mat, int tile) in new[]
             {
                 ("roof45", "thatch", thatch), ("gable45Wide", "plaster", plaster),
                 ("ridge45", "thatch", thatch), ("hip45", "thatch", thatch),
                 ("valley45", "thatch", thatch), ("eave45", "wood", planks),
                 ("doorFrame", "wood", planks), ("windowFrame", "wood", planks),
             })
    {
        var w = new BuildWorld();
        var probe = new PieceNode { DefId = id, Mat = mat, Pos = new Vec3(0, 0, 0), Yaw = 0.3 };
        w.PlacePiece(id, mat, new Vec3(0, -w.PieceAabb(probe).min.Y, 0), 0.3);
        Check(MeshBuilder.BuildAll(w).Values.All(m => TilesOk(m, tile)),
            $"texture: {id} carries {BuilderCatalog.Tiles[tile]} tile+lum");
    }
    var wd2 = new BuildWorld();
    wd2.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(0, 0, 0), 0));
    int decorTile = BuilderCatalog.TileForColor(BuilderCatalog.Decor["table"].Color);
    Check(MeshBuilder.BuildAll(wd2).Values.All(m => TilesOk(m, decorTile)),
        "texture: decor carries its colour tile+lum");
}

// ---- walls-down cut: straddlers emitted for shader clip, above-cut culled ----
// ChunkRenderer/Flames shaders discard fragments with world y > cut_y.
// That only slices cleanly if MeshBuilder still emits elements straddling
// the cut (minY < cut < maxY: door frame, bookshelf) while culling
// elements entirely above it (roof). Pin that contract headless.
{
    var w = new BuildWorld();
    w.Place(BuilderOps.RoomKeys(-8, -8, 8, 8, 1, 6, thin: true), "plaster");
    w.PlacePiece("doorFrame", "wood", new Vec3(0, 1.0, 4), 0); // 0..2 m, straddles 1.6
    w.PlacePiece("roof45", "thatch", new Vec3(0, 4.5, 0), 0);  // entirely above cut
    w.PlaceDecor(BuilderOps.DecorJson("bookshelf", new Vec3(-3, 0.5, 0), 0));
    var down = MeshBuilder.BuildAll(w, hideAboveY: 1.6).Values.ToList();
    float minY = float.MaxValue, maxY = float.MinValue;
    foreach (var m in down)
        for (int i = 1; i < m.Vertices.Length; i += 3)
        { minY = Math.Min(minY, m.Vertices[i]); maxY = Math.Max(maxY, m.Vertices[i]); }
    Check(down.Sum(m => m.Triangles) > 0 && minY < 1.6 && maxY > 1.6 && maxY < 3.0,
        $"walls-down: straddlers emitted to slice at cut, roof culled (y {minY:F2}..{maxY:F2})");
    var up = MeshBuilder.BuildAll(w).Values.ToList();
    float upMax = up.SelectMany(m => Enumerable.Range(0, m.Vertices.Length / 3)
        .Select(i => m.Vertices[i * 3 + 1])).Max();
    Check(upMax > maxY, $"walls-up: more structure than walls-down (maxY {upMax:F2} > {maxY:F2})");
}

// ---- square parkour modules: shared grid, merged mesh faces, pickup metadata ----
{
    var w = new BuildWorld();
    var module = BuilderCatalog.Stamps["moduleLanding"];
    var cells = BuilderOps.StampKeys(module, 0, 0, 0, 0)
        .Concat(BuilderOps.StampKeys(module, 4, 0, 0, 0)).ToList();
    w.Place(cells, "iron");
    var mesh = MeshBuilder.BuildAll(w).Values.Single();
    Check(w.Cells.Count == 32 && mesh.Triangles == 12,
        $"parkour modules: adjacent square landings merge into 12 triangles ({mesh.Triangles})");
    Check(BuilderOps.StampKeys(BuilderCatalog.Stamps["moduleCorner"], 0, 0, 0, 0).Count == 12
          && BuilderCatalog.Stamps["moduleTile"].Sx == BuilderCatalog.Stamps["moduleTile"].Sz
          && BuilderCatalog.Stamps["moduleDeck"].Sx == BuilderCatalog.Stamps["moduleDeck"].Sz,
        "parkour modules: square tiles, large decks, and corner module share the cell grid");

    var pickup = BuilderOps.DecorJson("mug", new Vec3(1, 0.5, 0), 0);
    Check(pickup["pickupable"]?.GetValue<bool>() == true,
        "pickup props: small props carry pickupable metadata");
    var decorWorld = new BuildWorld();
    decorWorld.Place(new[] { NodeKey.Cell(0, 0, 0) }, "stone");
    int mugId = decorWorld.PlaceDecor(pickup);
    decorWorld.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(0, 0.5, 0), 0));
    decorWorld.PlaceDecor(BuilderOps.DecorJson("candle", new Vec3(10, 0.5, 0), 0));
    var nearest = BuilderOps.NearestPickupableDecor(decorWorld.Decor,
        new Vec3(0, 0.5, 0), 2);
    Check(nearest is { Type: "mug" } && nearest.Id == mugId
          && BuilderOps.NearestPickupableDecor(decorWorld.Decor,
              new Vec3(0, 0.5, 0), 0.5) is null,
        "pickup props: select nearest pickupable within reach, excluding furniture and distant props");
    var loaded = new BuildWorld();
    loaded.Load(decorWorld.Serialize());
    Check(loaded.Decor.Any(n => n?["type"]?.GetValue<string>() == "mug"
                               && n["pickupable"]?.GetValue<bool>() == true),
        "pickup props: pickupable metadata survives save/load");
    var playSnapshot = decorWorld.Serialize();
    bool picked = nearest is not null && decorWorld.RemoveDecor(nearest.Id);
    if (picked)
        decorWorld.PlaceDecor(BuilderOps.DecorJson(nearest!.Type, new Vec3(2, 0.5, 0), 0));
    Check(picked && BuilderOps.NearestPickupableDecor(decorWorld.Decor,
            new Vec3(2, 0.5, 0), 0.5) is { Type: "mug" },
        "pickup props: remove and drop preserves the prop type and pickup behavior");
    decorWorld.Load(playSnapshot);
    Check(BuilderOps.NearestPickupableDecor(decorWorld.Decor,
            new Vec3(1, 0.5, 0), 0.5) is { Type: "mug" }
          && BuilderOps.NearestPickupableDecor(decorWorld.Decor,
              new Vec3(2, 0.5, 0), 0.5) is null,
        "pickup props: exiting play restores the original layout");
    var exported = BuildingExport.ExportJson(
        new BuildingFileData { Name = "Pickup props", World = decorWorld }, ExportTarget.Delver);
    Check(exported.Contains("\"pickupable\":true"),
        "pickup props: pickupable metadata is retained in building export");
}

// ---- furniture models: real sizes, wall and ceiling placement, work stations ----
{
    // The size table is generated from the GLBs; re-read them here so it can't go stale.
    string root = AppContext.BaseDirectory;
    while (!Directory.Exists(Path.Combine(root, "assets", "props"))) root = Path.GetDirectoryName(root)!;
    root = Path.Combine(root, "assets", "props");
    var stale = new List<string>();
    int files = 0;
    foreach (string file in Directory.GetFiles(root, "*.glb", SearchOption.AllDirectories))
    {
        files++;
        string key = Path.GetRelativePath(root, file).Replace('\\', '/')[..^4];
        byte[] b = File.ReadAllBytes(file);
        var g = JsonNode.Parse(b.AsSpan(20, BitConverter.ToInt32(b, 12)))!;
        double top = double.MinValue;
        int tris = 0;
        foreach (var node in g["nodes"]!.AsArray())
        {
            if (node!["mesh"] is not { } mesh) continue;
            foreach (var prim in g["meshes"]![mesh.GetValue<int>()]!["primitives"]!.AsArray())
            {
                double lift = node["translation"]?[1]?.GetValue<double>() ?? 0;
                top = Math.Max(top, lift + g["accessors"]![prim!["attributes"]!["POSITION"]!.GetValue<int>()]!["max"]![1]!.GetValue<double>());
                tris += g["accessors"]![prim["indices"]!.GetValue<int>()]!["count"]!.GetValue<int>() / 3;
            }
        }
        if (!PropModels.All.TryGetValue(key, out var m) || m.Tris != tris || Math.Abs(m.Max.Y - top) > 0.002) stale.Add(key);
    }
    Check(files == PropModels.All.Count && stale.Count == 0,
        $"models: size table matches the {files} GLB files ({string.Join(", ", stale)})");
    var missing = BuilderCatalog.Decor.Where(d => d.Value.Model is not { } m || !PropModels.All.ContainsKey(m)).Select(d => d.Key).ToList();
    Check(missing.Count == 0, $"models: every decor has one ({string.Join(", ", missing)})");
    // Footprints drive placement: a house model may not spill out of its own.
    var wide = BuilderCatalog.Decor.Where(d => d.Value.Model!.StartsWith("furniture/") && d.Value.Rule == "floor")
        .Where(d => DecorShape.Extent(d.Value) is var e
            && (Math.Max(-e.Min.X, e.Max.X) > d.Value.FpW * 0.25 + 0.01 || Math.Max(-e.Min.Z, e.Max.Z) > d.Value.FpD * 0.25 + 0.02))
        .Select(d => d.Key).ToList();
    Check(wide.Count == 0, $"models: house pieces stay inside their footprint ({string.Join(", ", wide)})");

    var bed = BuilderCatalog.Decor["bed"];
    var (bmin, bmax) = DecorShape.Bounds(bed, new Vec3(1, 0.5, 2), Math.PI / 2);
    Check(bmax.X - bmin.X > 1.9 && bmax.Z - bmin.Z < 1.1 && Math.Abs(bmin.Y - 0.5) < 1e-9,
        "models: bounds turn with the decor");
    // Web saves leave "bounds" null on beds, torches and hearths; they were invisible here.
    var web = JsonNode.Parse("{\"id\":1,\"type\":\"torch\",\"pos\":{\"x\":0,\"y\":2,\"z\":0},\"yaw\":0,\"bounds\":null}");
    Check(MeshBuilder.DecorBounds(web) is { } tb && tb.max.Z > 0.2 && tb.min.Y < 2,
        "models: decor from web saves without bounds still has a size");
    Check(DecorShape.SolidBoxes(BuilderCatalog.Decor["rug"]).Count == 0
          && DecorShape.SolidBoxes(BuilderCatalog.Decor["mug"]).Count == 0
          && DecorShape.SolidBoxes(bed).Count == 1
          && DecorShape.SolidBoxes(BuilderCatalog.Decor["tavernStairs"]).Count == 6,
        "models: rugs and pickups are not solid, stairs are six treads");

    var w = new BuildWorld();
    w.Place(BuilderOps.RoomKeys(-4, -4, 4, 4, 0, 5, thin: true), "wood");
    Check(BuilderOps.CeilingAbove(w, new Vec3(0, 0.5, 0)) is null, "ceiling: none under open sky");
    w.PlacePiece("floor", "wood", new Vec3(0, 2.6, 1), 0);
    Check(BuilderOps.CeilingAbove(w, new Vec3(0, 0.5, 1)) is { } cy && Math.Abs(cy - 2.5) < 1e-9
          && BuilderOps.CeilingAbove(w, new Vec3(0, 0.5, -1)) is null,
        "ceiling: underside of the floor piece overhead, only where it covers");
    int stairs = w.PlacePiece("stairs", "wood", new Vec3(0, 1.5, -1), 0);
    if (w.Pieces.TryGetValue(stairs, out var sp))
        Check(PieceShape.Column(sp, PieceShape.Parts("stairs")[0], 0, -1) is { } mid && Math.Abs((mid.lo + mid.hi) / 2 - 1.5) < 1e-6
              && Math.Abs(mid.hi - mid.lo - 0.2 * Math.Sqrt(2)) < 1e-6 && PieceShape.Column(sp, PieceShape.Parts("stairs")[0], 3, 0) is null,
            "pieces: vertical line through a 45 degree board");

    w = new BuildWorld();
    w.PlaceDecor(BuilderOps.DecorJson("storageShelf", new Vec3(0, 0, 0), 0));
    var before = Stations.Derive(w);
    Check(Stations.PawnTagForSegment(3, before) == "storage", "work: no forge, the pawn keeps tidying");
    w.PlaceDecor(BuilderOps.DecorJson("forge", new Vec3(4, 0, 0), 0));
    w.PlaceDecor(BuilderOps.DecorJson("doctorTable", new Vec3(-4, 0, 0), 0));
    var st = Stations.Derive(w);
    Check(Stations.PawnTagForSegment(3, st) == "blacksmith" && Stations.PawnTagForSegment(4, st) == "doctor"
          && Stations.PawnTagForSegment(2, st) == "storage" && Stations.PawnTagForSegment(9, st) == "sleep",
        "work: forge at segment 3, doctor's cot at 4");
    string smithy = BuildingExport.ExportJson(new BuildingFileData { Name = "Smithy", World = Floor(w) }, ExportTarget.Delver);
    Check(smithy.Contains("\"tag\":\"blacksmith\"") && smithy.Contains("\"tag\":\"doctor\""),
        "work: both stations are in the Delver export");

    static BuildWorld Floor(BuildWorld b) { b.Place(new[] { NodeKey.Cell(0, 0, 0) }, "stone"); return b; }
}

FeatureTests.Run(Check);
NavTests.Run(Check);
LogicTests.All(Check);

Console.WriteLine($"\n{pass} passed, {fail} failed");
return fail == 0 ? 0 : 1;
