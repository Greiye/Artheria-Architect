// Artheria : Architect (slice 2 builder) — the Godot builder.
// Sims-style orbit camera, bottom-dock tools mirroring the online sandbox,
// ghost preview, dirty-chunk rendering (see ChunkRenderer/MeshBuilder).
// Keys: 0 seed, 1 yard, 2 tavern, 3 gatehouse, R yaw15 (Shift rev), T/G pitch, V roll,
// F flip, arrows/PgUp/PgDn nudge ghost, middle-click copy piece, Ctrl+Z/Y,
// WASD pan, Q/E rotate camera, right/middle drag orbit, wheel zoom.
// Capture/bench: -- --capture=<png> --scene=seed|yard|tavern|gatehouse|features [--demo-edit] [--tab=Terrain]
using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main : Node3D
{
    private enum ToolKind { Wall, Room, Piece, Stamp, Decor, Paint, Carve, Replace,
        Roof, CopyBlueprint, Blueprint, Terrain, Foundation, Cellar,
        Machine, Link, Adjust, Use }

    private Camera3D _camera = null!;
    private ChunkRenderer _renderer = null!;
    private BuildWorld _world = new();
    private BuildingFileData _data = new() { Name = "Seed house" };

    private Vector3 _target = new(0, 1, 0);
    private float _yaw = 0.7f, _pitch = 0.62f, _dist = 26f;
    private bool _orbiting;

    private ToolKind _tool = ToolKind.Wall;
    private string _toolId = "wall";
    private string _mat = "plaster";
    private int _heightM = 3;
    private bool _thin = true;
    private int _yawSteps;   // 15-degree steps (pieces/decor); stamps use /6
    private int _pitchSteps;
    private int _rollSteps;
    private Vec3 _nudge;
    private Vector2 _lastMouse;
    private bool _minimalUi;
    private bool _wallsDown;
    private bool _textures = true;

    private bool _dragging;
    private (int x, int z) _dragStart;
    private int _dragBaseY;
    private string _ghostSig = "";
    private List<(Vector3 min, Vector3 max, NodeKey? key, int decorId)> _hitBoxes = new();

    private string? _capturePath;
    private int _captureFrames = -1;
    private int _captureFramesArg = 36;
    private float _zoomArg;
    private double _frameMsAccum;
    private long _lastTick;

    private static readonly string[] Fixtures =
        { "res://tests/fixtures/parkour-yard.building.json", "res://tests/fixtures/tavern.building.json" };

    public override void _Ready()
    {
        var sun = new DirectionalLight3D
        {
            RotationDegrees = new Vector3(-50, -35, 0),
            ShadowEnabled = true,
            DirectionalShadowMaxDistance = 220,
        };
        AddChild(sun);
        AddChild(new WorldEnvironment
        {
            Environment = new Godot.Environment
            {
                BackgroundMode = Godot.Environment.BGMode.Color,
                BackgroundColor = new Color(0.62f, 0.72f, 0.8f),
                AmbientLightSource = Godot.Environment.AmbientSource.Color,
                AmbientLightColor = new Color(0.55f, 0.58f, 0.62f),
                AmbientLightEnergy = 0.75f,
                TonemapMode = Godot.Environment.ToneMapper.Linear,
            },
        });
        _renderer = new ChunkRenderer();
        AddChild(_renderer);
        BuildFeatureNodes();
        _camera = new Camera3D { Fov = 55, Far = 600 };
        AddChild(_camera);
        BuildUi();
        BuildPawn();
        BuildPlayer();
        BuildSegmentUi();

        string scene = "seed";
        bool demoEdit = false;
        string? buildingArg = null;
        var useIds = new List<int>(); // --use=1,2: pull these levers after loading
        foreach (var arg in OS.GetCmdlineUserArgs())
        {
            if (arg.StartsWith("--capture=")) _capturePath = arg["--capture=".Length..];
            else if (arg.StartsWith("--scene=")) scene = arg["--scene=".Length..];
            else if (arg.StartsWith("--tab=")) { _tab = arg["--tab=".Length..]; RebuildTools(); RefreshButtonStates(); }
            else if (arg == "--demo-edit") demoEdit = true;
            else if (arg == "--minimal-ui") _minimalUi = true;
            else if (arg == "--walls-down") _wallsDown = true;
            else if (arg.StartsWith("--segment="))
                _segment = Stations.Mod(int.Parse(arg["--segment=".Length..]));
            else if (arg.StartsWith("--zoom="))
                _zoomArg = float.Parse(arg["--zoom=".Length..]);
            else if (arg.StartsWith("--capture-frames="))
                _captureFramesArg = int.Parse(arg["--capture-frames=".Length..]);
            else if (arg.StartsWith("--use="))
                foreach (string s in arg["--use=".Length..].Split(',')) useIds.Add(int.Parse(s));
            else if (arg.StartsWith("--building=")) buildingArg = arg["--building=".Length..];
        }
        if (buildingArg is not null) LoadBuilding(buildingArg);
        else if (scene == "tavern") LoadBuilding(Fixtures[1]);
        else if (scene == "yard") LoadBuilding(Fixtures[0]);
        else if (scene == "rotation") LoadRotationDemo();
        else if (scene == "roofkit") LoadRoofKitDemo();
        else if (scene == "features") LoadFeatureDemo();
        else if (scene == "gatehouse") LoadGatehouse();
        else LoadSeed();
        if (demoEdit) DemoEdit();
        foreach (int id in useIds) _sim!.Use(id);
        if (_zoomArg > 0) { _dist = _zoomArg; UpdateCamera(); }
        if (_minimalUi && _uiLayer is not null) _uiLayer.Visible = false;
        UpdateCamera();
        RefreshStats();
        if (_capturePath is not null)
        {
            _captureFrames = _captureFramesArg;
            _lastTick = (long)Time.GetTicksMsec();
        }
    }

    // ---------- scenes ----------
    private void LoadSeed()
    {
        if (_playMode) TogglePlayMode();
        _data = new BuildingFileData { Name = "Seed house", Front = "+z" };
        _world = _data.World;
        // 8x8 m house: roof45 tiles in two 2 m rows per side, gable45Wide
        // prisms fill both ends, ridge45 caps the top, eave45 trims eaves.
        _world.Place(BuilderOps.RoomKeys(-8, -8, 8, 8, 1, 6, thin: true), "plaster");
        _world.Carve(BuilderOps.WallRunKeys(-1, 8, 1, 8, 1, 4, thin: true)); // door hole
        foreach (int zz in new[] { -8, 8 })
            foreach (int wx in new[] { -6, 4 })
                _world.Carve(BuilderOps.WallRunKeys(wx, zz, wx + 2, zz, 3, 2, thin: true));
        for (int x = -3; x <= 3; x += 2)
        {
            // Roof def pitch rises toward +z at yaw 0: front slope (+z
            // eave) takes yaw pi, back slope yaw 0.
            _world.PlacePiece("roof45", "thatch", new Vec3(x, 4.5, 3), Math.PI);
            _world.PlacePiece("roof45", "thatch", new Vec3(x, 4.5, -3), 0);
            _world.PlacePiece("roof45", "thatch", new Vec3(x, 6.5, 1), Math.PI);
            _world.PlacePiece("roof45", "thatch", new Vec3(x, 6.5, -1), 0);
            _world.PlacePiece("ridge45", "thatch", new Vec3(x, 7.0, 0), 0);
            _world.PlacePiece("eave45", "wood", new Vec3(x, 3.42, 4.08), Math.PI);
            _world.PlacePiece("eave45", "wood", new Vec3(x, 3.42, -4.08), 0);
        }
        foreach (double gx in new[] { -4.0, 4.0 })
            _world.PlacePiece("gable45Wide", "plaster",
                new Vec3(gx, 5.5, 0), Math.PI / 2);
        _world.PlacePiece("doorFrame", "wood", new Vec3(0, 1.5, 4), 0);
        foreach (double zz in new[] { -4.0, 4.0 })
            foreach (double wx in new[] { -2.5, 2.5 })
                _world.PlacePiece("windowFrame", "wood",
                    new Vec3(wx, 2.0, zz), zz > 0 ? 0 : Math.PI);
        _world.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(-1.5, 0.5, 0), 0));
        _world.PlaceDecor(BuilderOps.DecorJson("chair", new Vec3(-1.5, 0.5, 1.25), Math.PI));
        // Two pickup props on the dining table for the Play-mode interaction demo.
        _world.PlaceDecor(BuilderOps.DecorJson("candle", new Vec3(-1.75, 1.28, 0), 0));
        _world.PlaceDecor(BuilderOps.DecorJson("mug", new Vec3(-1.25, 1.28, 0), 0));
        _world.PlaceDecor(BuilderOps.DecorJson("hearth", new Vec3(-3, 0.5, -2.5), 0));
        _world.PlaceDecor(BuilderOps.DecorJson("bed", new Vec3(2.5, 0.5, -2.5), 0));
        _world.PlaceDecor(BuilderOps.DecorJson("barrel", new Vec3(1.25, 0.5, 3.25), 0));
        _world.PlaceDecor(BuilderOps.DecorJson("bookshelf", new Vec3(0.5, 0.5, -3.5), 0));
        // Furniture stations: pawn cooks/eats/stores/sleeps here.
        _world.PlaceDecor(BuilderOps.DecorJson("stove", new Vec3(-3, 0.5, 2.5), Math.PI / 2));
        _world.PlaceDecor(BuilderOps.DecorJson("storageShelf", new Vec3(3.25, 0.5, 2.5), -Math.PI / 2));
        _world.PlaceDecor(BuilderOps.DecorJson("torch", new Vec3(1.5, 2, 3.925), Math.PI));
        // Work stations: the doctor's cot inside, the forge in the open west of the house.
        _world.PlaceDecor(BuilderOps.DecorJson("doctorTable", new Vec3(2.9, 0.5, 0.5), -Math.PI / 2));
        _world.PlaceDecor(BuilderOps.DecorJson("forge", new Vec3(-6, 0, 0), -Math.PI / 2));
        _target = new Vector3(0, 1.2f, 0);
        _dist = 24f;
        AfterLoad();
    }

    // Capture/demo scene: roof kit + gables + openings on a stone platform.
    private void LoadRoofKitDemo()
    {
        _data = new BuildingFileData { Name = "Roof kit", Front = "+z" };
        _world = _data.World;
        _world.Place(BuilderOps.RoomKeys(-16, -10, 16, 10, 0, 1, thin: false), "stone");
        void Rest(string id, string mat, double x, double z, double yaw = 0)
        {
            var probe = new PieceNode { DefId = id, Mat = mat, Pos = new Vec3(x, 0, z), Yaw = yaw };
            double y = -_world.PieceAabb(probe).min.Y; // platform floor top y=0
            _world.PlacePiece(id, mat, new Vec3(x, y, z), yaw);
        }
        // Left: roof30 pair + gable30 ends + ridge30 + eave30.
        for (int x = -6; x <= -4; x += 2)
        {
            Rest("roof30", "thatch", x, 1, Math.PI);
            Rest("roof30", "thatch", x, -1);
            Rest("ridge30", "thatch", x, 0);
            Rest("eave30", "wood", x, 2.6, Math.PI);
        }
        Rest("gable30", "plaster", -7.5, 0, Math.PI / 2);
        Rest("gable45", "plaster", -1.5, 0, Math.PI / 2);
        // Right: hip/valley corners + door/window frames standing.
        Rest("hip45", "thatch", 2, 0);
        Rest("hip30", "thatch", 5, 0);
        Rest("valley45", "thatch", 2, 3);
        Rest("valley30", "thatch", 5, 3);
        Rest("doorFrame", "wood", 2, -3);
        Rest("windowFrame", "wood", 4, -3);
        _target = new Vector3(0, 0.8f, 0);
        _dist = 20f;
        _yaw = 0.55f;
        AfterLoad();
    }

    // Capture/demo scene for the 15-degree rotation slice.
    private void LoadRotationDemo()
    {
        _data = new BuildingFileData { Name = "Rotation demo", Front = "+z" };
        _world = _data.World;
        _world.Place(BuilderOps.RoomKeys(-14, -8, 14, 8, 0, 1, thin: false), "stone");
        // Roof 30 flipped (pitch +180) as a slanted floor panel.
        _world.PlacePiece("roof30", "thatch", new Vec3(-4.5, 0.65, 0), 0, pitchSteps: 12);
        // Roof 30 pitched to vertical as a slanted-wall panel.
        _world.PlacePiece("roof30", "thatch", new Vec3(-1, 1.15, -1), 0, pitchSteps: 8);
        // Pipe stood vertical by roll 90 (length is +x), climbable by tag.
        _world.PlacePiece("pipe", "iron", new Vec3(2, 2, -1), 0, rollSteps: 6);
        _world.PlacePiece("climbPole", "iron", new Vec3(3.5, 1.5, -1), 0);
        // Beam rolled 15 degrees, floor yawed 30 degrees: uneven-terrain pieces.
        _world.PlacePiece("beam", "wood", new Vec3(2.75, 0.35, 2), 0, rollSteps: 1);
        _world.PlacePiece("floor", "wood", new Vec3(-3.5, 0.1, 3), 2 * BuildWorld.StepRad);
        _target = new Vector3(0, 1.2f, 0);
        _dist = 13f;
        _yaw = 0.55f;
        AfterLoad();
    }

    private void LoadBuilding(string path)
    {
        if (_playMode) TogglePlayMode();
        string json = path.StartsWith("res://")
            ? FileAccess.GetFileAsString(path)
            : System.IO.File.ReadAllText(path);
        _data = BuildingExport.Parse(json);
        _world = _data.World;
        var bounds = WorldBounds();
        _target = bounds.GetCenter();
        _dist = Mathf.Max(14f, bounds.Size.Length() * 0.85f);
        AfterLoad();
    }

    private void LoadEmpty()
    {
        if (_playMode) TogglePlayMode();
        _data = new BuildingFileData { Name = "Untitled" };
        _world = _data.World;
        _target = new Vector3(0, 1, 0);
        _dist = 24f;
        AfterLoad();
    }

    private void AfterLoad()
    {
        _playStart = DefaultPlayStart;
        _renderer.RebuildAll(_world, HideCut());
        RebuildHitBoxes();
        _renderer.ClearGhost();
        _ghostSig = "";
        UpdateCamera();
        RefreshStats();
        SeekSegmentStation(auto: false);
    }

    private double? HideCut() => _wallsDown ? 1.6 : null;

    private Aabb WorldBounds()
    {
        var bounds = new Aabb();
        bool first = true;
        foreach (var k in _world.AllNodes())
        {
            var (min, max) = k.IsPiece
                ? _world.PieceAabb(_world.Pieces[k.PieceId]) : _world.BoxOf(k);
            var a = new Aabb(V(min), V(max) - V(min));
            bounds = first ? a : bounds.Merge(a);
            first = false;
        }
        return first ? new Aabb(Vector3.Zero, Vector3.One * 8) : bounds;
    }

    private void RebuildHitBoxes()
    {
        _hitBoxes = new List<(Vector3, Vector3, NodeKey?, int)>();
        foreach (var (id, p) in _world.Pieces)
        {
            var (min, max) = _world.PieceAabb(p);
            _hitBoxes.Add((V(min), V(max), NodeKey.Piece(id), 0));
        }
        foreach (var n in _world.Decor)
            if (MeshBuilder.DecorBounds(n) is { } b && n is JsonObject d)
                _hitBoxes.Add((V(b.min), V(b.max), null, d["id"]?.GetValue<int>() ?? 0));
    }

    private void DemoEdit()
    {
        ApplyPlace(BuilderOps.WallRunKeys(12, -4, 12, 6, 0, 6, thin: true));
        _world.PlaceDecor(BuilderOps.DecorJson("table", new Vec3(7.5, 0, -1), 0));
        _renderer.RebuildChunks(_world,
            MeshBuilder.ChunksForBox(new Vec3(6, 0, 1), new Vec3(8, 2, 5)), HideCut());
        RebuildHitBoxes();
        var ghostKeys = BuilderOps.WallRunKeys(-16, 14, -8, 14, 0, 6, thin: true);
        _renderer.SetGhost(GhostBoxes(ghostKeys), BuilderOps.PlacementValid(_world, ghostKeys));
        RefreshStats();
    }

    // ---------- editing ----------
    private void DirtyFor(IEnumerable<NodeKey> keys, IEnumerable<NodeKey>? extra = null)
    {
        var chunks = new HashSet<ChunkKey>();
        void Add(NodeKey k)
        {
            Vec3 min, max;
            if (k.IsPiece && _world.Pieces.TryGetValue(k.PieceId, out var p))
                (min, max) = _world.PieceAabb(p);
            else (min, max) = _world.BoxOf(k);
            foreach (var ch in MeshBuilder.ChunksForBox(min, max)) chunks.Add(ch);
        }
        foreach (var k in keys) Add(k);
        if (extra is not null) foreach (var k in extra) Add(k);
        _renderer.RebuildChunks(_world, chunks, HideCut());
        RebuildHitBoxes();
        RefreshStats();
    }

    private void ApplyPlace(List<NodeKey> keys)
    {
        if (keys.Count == 0) return;
        DirtyFor(keys, _world.Place(keys, _mat));
    }

    private void ApplyCarve(List<NodeKey> keys)
    {
        if (keys.Count == 0) return;
        DirtyFor(keys, _world.Carve(keys));
    }

    private void DoUndo()
    {
        if (_world.Undo()) { _renderer.RebuildAll(_world, HideCut()); RebuildHitBoxes(); RefreshStats(); }
    }

    private void DoRedo()
    {
        if (_world.Redo()) { _renderer.RebuildAll(_world, HideCut()); RebuildHitBoxes(); RefreshStats(); }
    }

    // ---------- raycast ----------
    private readonly record struct Hit(bool Has, Vector3 Point, Vector3 Normal,
        NodeKey? Key, int DecorId, bool Ground, int Roof = -1);

    private Hit Raycast(Vector2 screen, bool groundOnly = false)
    {
        Vector3 o = _camera.ProjectRayOrigin(screen);
        Vector3 d = _camera.ProjectRayNormal(screen);
        float bestT = float.MaxValue;
        Hit best = default;
        if (_world.Terrain.Raycast(new Vec3(o.X, o.Y, o.Z), new Vec3(d.X, d.Y, d.Z), 600) is { } g)
        {
            bestT = (float)g;
            best = new Hit(true, o + d * bestT, Vector3.Up, null, 0, true);
        }
        if (groundOnly) return best;
        // Walls down: start below the cut, so hidden roofs and walls can't be hit. The
        // ground is never cut, so a hill above the cut still is.
        if (HideCut() is { } cut && o.Y > cut && d.Y < -0.0001f)
        {
            float skip = ((float)cut - 0.001f - o.Y) / d.Y;
            if (bestT <= skip) return best;
            o += d * skip;
            if (best.Has) bestT -= skip;
        }
        Vec3 ro = new(o.X, o.Y, o.Z), rd = new(d.X, d.Y, d.Z);
        if (!_wallsDown)
            foreach (var (i, roof) in _world.RoofsWithIndex())
                if (roof.Raycast(ro, rd, Math.Min(bestT, 600)) is { } rt && rt < bestT)
                {
                    bestT = (float)rt;
                    best = new Hit(true, o + d * bestT, Vector3.Up, null, 0, false, i);
                }
        foreach (var (min, max, key, decorId) in _hitBoxes)
        {
            if (RayBox(o, d, min, max, out float t, out Vector3 n) && t < bestT)
            {
                bestT = t;
                best = new Hit(true, o + d * t, n, key, decorId, false);
            }
        }
        float marchTo = Math.Min(bestT, 260f);
        for (float t = 0.05f; t < marchTo; t += 0.05f)
        {
            Vector3 p = o + d * t;
            int cx = (int)Math.Floor(p.X / 0.5), cy = (int)Math.Floor(p.Y / 0.5),
                cz = (int)Math.Floor(p.Z / 0.5);
            NodeKey? hitKey = null;
            if (cy >= -100 && _world.Cells.ContainsKey(BuildWorld.K(cx, cy, cz)))
                hitKey = NodeKey.Cell(cx, cy, cz);
            else
            {
                int wz = (int)Math.Round(p.Z / 0.5), wx = (int)Math.Round(p.X / 0.5);
                double half = _world.Thin / 2 + 0.02;
                if (Math.Abs(p.Z - wz * 0.5) < half
                    && _world.Walls.ContainsKey(BuildWorld.EK(cx, cy, wz, 0)))
                    hitKey = NodeKey.Wall(cx, cy, wz, 0);
                else if (Math.Abs(p.X - wx * 0.5) < half
                    && _world.Walls.ContainsKey(BuildWorld.EK(wx, cy, cz, 1)))
                    hitKey = NodeKey.Wall(wx, cy, cz, 1);
            }
            if (hitKey is { } hk)
                return new Hit(true, p, DominantNormal(d), hk, 0, false);
        }
        return best;
    }

    private static Vector3 DominantNormal(Vector3 d)
    {
        float ax = Math.Abs(d.X), ay = Math.Abs(d.Y), az = Math.Abs(d.Z);
        if (ay >= ax && ay >= az) return d.Y < 0 ? Vector3.Up : Vector3.Down;
        if (ax >= az) return d.X < 0 ? Vector3.Right : Vector3.Left;
        return d.Z < 0 ? Vector3.Back : Vector3.Forward;
    }

    private static bool RayBox(Vector3 o, Vector3 d, Vector3 min, Vector3 max,
        out float tHit, out Vector3 normal)
    {
        tHit = 0; normal = Vector3.Up;
        float tmin = 0, tmax = float.MaxValue;
        int axis = -1; float sign = 0;
        float[] oo = { o.X, o.Y, o.Z }, dd = { d.X, d.Y, d.Z };
        float[] lo = { min.X, min.Y, min.Z }, hi = { max.X, max.Y, max.Z };
        for (int i = 0; i < 3; i++)
        {
            if (Math.Abs(dd[i]) < 1e-8f)
            {
                if (oo[i] < lo[i] || oo[i] > hi[i]) return false;
                continue;
            }
            float inv = 1f / dd[i];
            float t0 = (lo[i] - oo[i]) * inv, t1 = (hi[i] - oo[i]) * inv;
            float s = -1;
            if (t0 > t1) { (t0, t1) = (t1, t0); s = 1; }
            if (t0 > tmin) { tmin = t0; axis = i; sign = s; }
            tmax = Math.Min(tmax, t1);
            if (tmax < tmin) return false;
        }
        tHit = tmin;
        normal = axis switch
        {
            -1 => Vector3.Up, // ray starts inside: the walls-down cut runs through it
            0 => new Vector3(sign, 0, 0),
            1 => new Vector3(0, sign, 0),
            _ => new Vector3(0, 0, sign),
        };
        return true;
    }

    // ---------- tool targets / ghost ----------
    private static (int x, int z) GridPoint(Vector3 p) =>
        ((int)Math.Round(p.X / 0.5), (int)Math.Round(p.Z / 0.5));

    private (int x, int y, int z) TargetCell(Hit hit)
    {
        Vector3 p = hit.Point + hit.Normal * 0.26f;
        return ((int)Math.Floor(p.X / 0.5),
                Math.Max(GroundCell(p), (int)Math.Floor(p.Y / 0.5)),
                (int)Math.Floor(p.Z / 0.5));
    }

    private List<NodeKey> CurrentKeys(Hit hit)
    {
        int h = _heightM * 2;
        switch (_tool)
        {
            case ToolKind.Wall:
            case ToolKind.Room:
            {
                var end = GridPoint(hit.Point);
                var start = _dragging ? _dragStart : end;
                int baseY = _dragging ? _dragBaseY
                    : BaseLevel(hit.Point);
                return _tool == ToolKind.Wall
                    ? BuilderOps.WallRunKeys(start.x, start.z, end.x, end.z, baseY, h, _thin)
                    : BuilderOps.RoomKeys(start.x, start.z, end.x, end.z, baseY, h, _thin);
            }
            case ToolKind.Stamp:
            {
                var stamp = BuilderCatalog.Stamps[_toolId];
                var (tx, ty, tz) = TargetCell(hit);
                int stampSteps = ((_yawSteps / 6) % 4 + 4) % 4; // stamps: 90 deg
                bool rot = stampSteps % 2 == 1;
                int sx = rot ? stamp.Sz : stamp.Sx, sz = rot ? stamp.Sx : stamp.Sz;
                return BuilderOps.StampKeys(stamp, tx - sx / 2, ty, tz - sz / 2, stampSteps);
            }
            default:
                return new List<NodeKey>();
        }
    }

    private List<(Vector3 min, Vector3 max)> GhostBoxes(IReadOnlyList<NodeKey> keys)
    {
        var boxes = new List<(Vector3, Vector3)>(keys.Count);
        foreach (var k in keys)
        {
            var (min, max) = _world.BoxOf(k);
            boxes.Add((V(min), V(max)));
        }
        return boxes;
    }

    // Climbing poles snap to vertical: pitch/roll forced to zero.
    private int EffPitch => _toolId == "climbPole" ? 0 : _pitchSteps;
    private int EffRoll => _toolId == "climbPole" ? 0 : _rollSteps;

    private PieceNode Probe(Vec3 pos) => new()
    {
        DefId = _toolId, Mat = _mat, Pos = pos,
        Yaw = _yawSteps * BuildWorld.StepRad,
        PitchSteps = EffPitch, RollSteps = EffRoll,
    };

    private Vec3 PieceTarget(Hit hit)
    {
        double x = Math.Round(hit.Point.X / 0.5) * 0.5;
        double z = Math.Round(hit.Point.Z / 0.5) * 0.5;
        // Rest the rotated AABB bottom on the hit surface, whatever the tilt.
        var probe = Probe(new Vec3(x, 0, z));
        double y = hit.Point.Y - _world.PieceAabb(probe).min.Y;
        var pos = SnapToCorners(new Vec3(x, y, z));
        return pos + _nudge;
    }

    /// <summary>Snap ghost corners to nearby placed-piece corners (<=0.25 m).</summary>
    private Vec3 SnapToCorners(Vec3 pos)
    {
        var ghost = BuildWorld.PieceCorners(Probe(pos));
        Vec3 best = pos;
        double bestLen = 0.25;
        foreach (var (_, p) in _world.Pieces)
            foreach (var c in BuildWorld.PieceCorners(p))
                foreach (var g in ghost)
                {
                    var delta = c - g;
                    if (delta.Length < bestLen) { bestLen = delta.Length; best = pos + delta; }
                }
        return best;
    }

    private void UpdateGhost(Vector2 screen)
    {
        var hit = Raycast(screen);
        if (!hit.Has) { _renderer.ClearGhost(); _ghostSig = ""; return; }
        string sig = $"{_tool}|{_toolId}|{_mat}|{_heightM}|{_thin}|{_yawSteps}|{_pitchSteps}|{_rollSteps}|{_nudge}|" +
                     $"{hit.Point.X:F1},{hit.Point.Y:F1},{hit.Point.Z:F1}|{_dragging}|{_dragStart}|{FeatureSig()}";
        if (sig == _ghostSig) return;
        _ghostSig = sig;
        if (FeatureGhost(hit)) return;
        switch (_tool)
        {
            case ToolKind.Machine or ToolKind.Link or ToolKind.Adjust or ToolKind.Use:
                MachineGhost(hit, screen);
                break;
            case ToolKind.Wall:
            case ToolKind.Room:
            case ToolKind.Stamp:
            {
                var keys = CurrentKeys(hit);
                _renderer.SetGhost(GhostBoxes(keys), BuilderOps.PlacementValid(_world, keys));
                break;
            }
            case ToolKind.Piece:
            {
                var probe = Probe(PieceTarget(hit));
                var corners = BuildWorld.PieceCorners(probe);
                var vc = new Vector3[8];
                double lowest = double.MaxValue; // height above the ground under each corner
                for (int i = 0; i < 8; i++)
                {
                    vc[i] = V(corners[i]);
                    lowest = Math.Min(lowest, corners[i].Y - _world.Terrain.HeightAt(corners[i].X, corners[i].Z));
                }
                _renderer.SetGhostOriented(vc, lowest >= (_world.Terrain.IsLevel ? -0.01 : -0.5));
                break;
            }
            case ToolKind.Decor:
            {
                var (pos, yaw, valid) = DecorPlacement(hit);
                _renderer.SetDecorGhost(_toolId, pos, yaw, valid);
                break;
            }
            case ToolKind.Paint:
            case ToolKind.Carve:
            case ToolKind.Replace:
            {
                if (hit.Key is { } k)
                {
                    var (min, max) = k.IsPiece
                        ? _world.PieceAabb(_world.Pieces[k.PieceId]) : _world.BoxOf(k);
                    _renderer.SetGhost(new List<(Vector3, Vector3)> { (V(min), V(max)) },
                        _tool != ToolKind.Carve);
                }
                else _renderer.ClearGhost();
                break;
            }
        }
    }

    private void ClickTool(Vector2 screen, bool pressed)
    {
        if (_playMode) return;
        if (!pressed && _sculpting) { EndSculpt(); return; }
        var hit = Raycast(screen);
        if (!hit.Has) return;
        if (FeatureClick(screen, hit, pressed)) return;
        if (ClickMachineTool(hit, screen, pressed)) return;
        if (_tool is ToolKind.Wall or ToolKind.Room)
        {
            if (pressed)
            {
                _dragging = true;
                _dragStart = GridPoint(hit.Point);
                _dragBaseY = BaseLevel(hit.Point);
            }
            else if (_dragging)
            {
                var keys = CurrentKeys(hit);
                _dragging = false;
                ApplyPlace(keys);
            }
            _ghostSig = "";
            UpdateGhost(screen);
            return;
        }
        if (!pressed) return;
        switch (_tool)
        {
            case ToolKind.Stamp:
                ApplyPlace(CurrentKeys(hit));
                break;
            case ToolKind.Piece:
            {
                var pos = PieceTarget(hit);
                _world.PlacePiece(_toolId, _mat, pos,
                    _yawSteps * BuildWorld.StepRad, EffPitch, EffRoll);
                _nudge = new Vec3(0, 0, 0);
                var def = Catalog.Pieces[_toolId];
                _renderer.RebuildChunks(_world, MeshBuilder.ChunksForBox(
                    pos - new Vec3(def.Sx, def.Sy, def.Sz),
                    pos + new Vec3(def.Sx, def.Sy, def.Sz)), HideCut());
                RebuildHitBoxes();
                RefreshStats();
                break;
            }
            case ToolKind.Decor:
            {
                var (pos, yaw, valid) = DecorPlacement(hit);
                if (!valid)
                {
                    _hintLabel.Text = BuilderCatalog.Decor[_toolId].Rule switch
                    {
                        "wall" => "Point at the side of a wall.",
                        "ceiling" => "Needs a ceiling or roof above.",
                        _ => "Point at a floor.",
                    };
                    break;
                }
                _world.PlaceDecor(BuilderOps.DecorJson(_toolId, pos, yaw));
                _renderer.RebuildChunks(_world, MeshBuilder.ChunksForBox(
                    pos - new Vec3(2, 0, 2), pos + new Vec3(2, 2, 2)), HideCut());
                RebuildHitBoxes();
                RefreshStats();
                break;
            }
            case ToolKind.Paint:
                if (hit.Roof >= 0)
                {
                    _world.PaintRoof(hit.Roof, RoofDef.ColorFor(_mat));
                    RefreshStats();
                }
                else if (hit.Key is { } pk)
                {
                    _world.Paint(new[] { pk }, Catalog.Materials[_mat].Color);
                    DirtyFor(new[] { pk });
                }
                break;
            case ToolKind.Replace:
                if (hit.Key is { } rk)
                {
                    _world.ReplaceMaterial(new[] { rk }, _mat);
                    DirtyFor(new[] { rk });
                }
                break;
            case ToolKind.Carve:
                if (hit.DecorId > 0)
                {
                    _world.RemoveDecor(hit.DecorId);
                    _renderer.RebuildChunks(_world, MeshBuilder.ChunksForBox(
                        new Vec3(hit.Point.X - 2, 0, hit.Point.Z - 2),
                        new Vec3(hit.Point.X + 2, 2, hit.Point.Z + 2)), HideCut());
                    RebuildHitBoxes();
                    RefreshStats();
                }
                else if (hit.Roof >= 0)
                {
                    _world.RemoveRoof(hit.Roof);
                    RefreshStats();
                }
                else if (hit.Key is { } ck) ApplyCarve(new List<NodeKey> { ck });
                break;
        }
        _ghostSig = "";
        UpdateGhost(screen);
    }

    // ---------- input / camera ----------
    public override void _UnhandledInput(InputEvent e)
    {
        NoteInput();
        if (_playMode && e is InputEventKey { Pressed: true, Echo: false } playKey)
        {
            if (playKey.Keycode == Key.E)
            {
                if (_heldPropType is not null || !UseNearestMachine()) TogglePickupDrop();
            }
            else if (playKey.Keycode == Key.Space) _jumpRequested = true;
            else if (playKey.Keycode == Key.Escape) TogglePlayMode();
            return;
        }
        if (_playMode && e is InputEventKey) return;
        if (e is InputEventMouseButton mb)
        {
            if (_playMode && mb.ButtonIndex == MouseButton.Left) return;
            if (mb.ButtonIndex == MouseButton.Middle && mb.Pressed
                && !_playMode && CopyPieceAt(mb.Position))
            {
                // eyedropper consumed the click; no orbit
            }
            else if (mb.ButtonIndex is MouseButton.Right or MouseButton.Middle)
                _orbiting = mb.Pressed;
            else if (mb.ButtonIndex == MouseButton.Left)
                ClickTool(mb.Position, mb.Pressed);
            else if (mb.Pressed && mb.ButtonIndex == MouseButton.WheelUp)
            { _dist = Mathf.Max(3, _dist * 0.9f); UpdateCamera(); }
            else if (mb.Pressed && mb.ButtonIndex == MouseButton.WheelDown)
            { _dist = Mathf.Min(300, _dist * 1.1f); UpdateCamera(); }
        }
        else if (e is InputEventMouseMotion mm)
        {
            _lastMouse = mm.Position;
            if (_orbiting)
            {
                _yaw -= mm.Relative.X * 0.005f;
                _pitch = Mathf.Clamp(_pitch + mm.Relative.Y * 0.005f, 0.05f, 1.45f);
                UpdateCamera();
            }
            else if (!_playMode) UpdateGhost(mm.Position);
        }
        else if (e is InputEventKey { Pressed: true } key)
        {
            if (key.CtrlPressed && key.Keycode == Key.Z) DoUndo();
            else if (key.CtrlPressed && key.Keycode == Key.Y) DoRedo();
            else if (key.Keycode == Key.R)
            {
                int step = _tool == ToolKind.Piece ? 1 : 6; // stamps/decor groups: 90 deg
                _yawSteps = Mod24(_yawSteps + (key.ShiftPressed ? -step : step));
                RefreshGhost();
            }
            else if (key.Keycode == Key.T) { _pitchSteps = Mod24(_pitchSteps + 1); RefreshGhost(); }
            else if (key.Keycode == Key.G) { _pitchSteps = Mod24(_pitchSteps - 1); RefreshGhost(); }
            else if (key.Keycode == Key.V)
            { _rollSteps = Mod24(_rollSteps + (key.ShiftPressed ? -1 : 1)); RefreshGhost(); }
            else if (key.Keycode == Key.F) { _pitchSteps = Mod24(_pitchSteps + 12); RefreshGhost(); }
            else if (key.Keycode == Key.Left) { _nudge += new Vec3(-0.25, 0, 0); RefreshGhost(); }
            else if (key.Keycode == Key.Right) { _nudge += new Vec3(0.25, 0, 0); RefreshGhost(); }
            else if (key.Keycode == Key.Up) { _nudge += new Vec3(0, 0, -0.25); RefreshGhost(); }
            else if (key.Keycode == Key.Down) { _nudge += new Vec3(0, 0, 0.25); RefreshGhost(); }
            else if (key.Keycode == Key.Pageup) { _nudge += new Vec3(0, 0.25, 0); RefreshGhost(); }
            else if (key.Keycode == Key.Pagedown) { _nudge += new Vec3(0, -0.25, 0); RefreshGhost(); }
            else if (key.Keycode == Key.Key0) LoadSeed();
            else if (key.Keycode == Key.Key1) LoadBuilding(Fixtures[0]);
            else if (key.Keycode == Key.Key2) LoadBuilding(Fixtures[1]);
            else if (key.Keycode == Key.Key3) LoadGatehouse();
            else if (key.Keycode == Key.Escape) { _dragging = false; _linkFrom = 0; CancelFeature(); }
        }
    }

    private static int Mod24(int s) => ((s % 24) + 24) % 24;

    private void RefreshGhost() { _ghostSig = ""; UpdateGhost(_lastMouse); }

    /// <summary>Middle-click eyedropper: copy piece def/material/rotation.</summary>
    private bool CopyPieceAt(Vector2 screen)
    {
        var hit = Raycast(screen);
        if (hit.Key is not { IsPiece: true } k
            || !_world.Pieces.TryGetValue(k.PieceId, out var p)) return false;
        _tool = ToolKind.Piece;
        _toolId = p.DefId;
        _mat = p.Mat;
        _yawSteps = Mod24((int)Math.Round(p.Yaw / BuildWorld.StepRad));
        _pitchSteps = Mod24(p.PitchSteps);
        _rollSteps = Mod24(p.RollSteps);
        _nudge = new Vec3(0, 0, 0);
        _hintLabel.Text = $"Copied {Catalog.Pieces[p.DefId].Name}. " +
            "R yaw15 T/G pitch V roll F flip, arrows nudge.";
        RefreshButtonStates();
        RefreshGhost();
        return true;
    }

    public override void _Process(double delta)
    {
        if (!_playMode)
        {
            Vector3 fwd = new(-Mathf.Sin(_yaw), 0, -Mathf.Cos(_yaw));
            Vector3 right = new(Mathf.Cos(_yaw), 0, -Mathf.Sin(_yaw));
            Vector3 move = Vector3.Zero;
            if (Input.IsKeyPressed(Key.W)) move += fwd;
            if (Input.IsKeyPressed(Key.S)) move -= fwd;
            if (Input.IsKeyPressed(Key.D)) move += right;
            if (Input.IsKeyPressed(Key.A)) move -= right;
            if (move != Vector3.Zero)
            {
                _idleSeconds = 0;
                float speed = _dist * 0.55f * (Input.IsKeyPressed(Key.Shift) ? 2.5f : 1f);
                _target += move.Normalized() * speed * (float)delta;
                UpdateCamera();
            }
            if (Input.IsKeyPressed(Key.Q)) { _yaw += (float)delta * 1.2f; UpdateCamera(); }
            if (Input.IsKeyPressed(Key.E)) { _yaw -= (float)delta * 1.2f; UpdateCamera(); }
        }

        ProcessFeatures(delta);
        ProcessPawn(delta);
        ProcessMachines(delta);
        ProcessFlames(delta);
        if (_captureFrames > 0)
        {
            long now = (long)Time.GetTicksMsec();
            _frameMsAccum += now - _lastTick;
            _lastTick = now;
            if (--_captureFrames == 0) FinishCapture();
        }
    }

    private void FinishCapture()
    {
        double avgMs = _frameMsAccum / Math.Max(1, _captureFramesArg);
        long drawCalls = (long)Performance.GetMonitor(
            Performance.Monitor.RenderTotalDrawCallsInFrame);
        long prims = (long)Performance.GetMonitor(
            Performance.Monitor.RenderTotalPrimitivesInFrame);
        GD.Print($"PERF scene={_data.Name} chunks={_renderer.ChunkCount} " +
                 $"meshTris={_renderer.Triangles} drawCalls={drawCalls} prims={prims} " +
                 $"frameMs={avgMs:F2} rebuildMs={_renderer.LastRebuildMs:F2} " +
                 $"cells={_world.Cells.Count} walls={_world.Walls.Count} " +
                 $"pieces={_world.Pieces.Count} decor={_world.Decor.Count} " +
                 $"cost={BuilderOps.Cost(_world)}");
        var img = GetViewport().GetTexture().GetImage();
        img.SavePng(_capturePath!);
        GD.Print($"CAPTURE saved {_capturePath} {img.GetWidth()}x{img.GetHeight()}");
        GetTree().Quit();
    }

    private void UpdateCamera()
    {
        var offset = new Vector3(
            Mathf.Cos(_pitch) * Mathf.Sin(_yaw),
            Mathf.Sin(_pitch),
            Mathf.Cos(_pitch) * Mathf.Cos(_yaw)) * _dist;
        _camera.Position = _target + offset;
        _camera.LookAt(_target, Vector3.Up);
    }

    private static Vector3 V(Vec3 v) => new((float)v.X, (float)v.Y, (float)v.Z);

    // One merged mesh of low-poly pines (trunk + 3 cones, vertex colours).
    private static MeshInstance3D MakeTrees(Terrain ground)
    {
        var verts = new List<Vector3>();
        var normals = new List<Vector3>();
        var colors = new List<Color>();
        var indices = new List<int>();
        var rng = new Random(20261226);
        void Cone(Vector3 centre, float radius, float height, Color col)
        {
            const int seg = 7;
            int b = verts.Count;
            verts.Add(centre + Vector3.Up * height);
            normals.Add(Vector3.Up);
            colors.Add(col);
            for (int i = 0; i < seg; i++)
            {
                float a = i * Mathf.Tau / seg;
                var p = centre + new Vector3(Mathf.Cos(a) * radius, 0, Mathf.Sin(a) * radius);
                verts.Add(p);
                normals.Add(new Vector3(Mathf.Cos(a), 0.4f, Mathf.Sin(a)).Normalized());
                colors.Add(col);
            }
            for (int i = 0; i < seg; i++)
            {
                indices.Add(b);
                indices.Add(b + 1 + (i + 1) % seg);
                indices.Add(b + 1 + i);
            }
        }
        void Trunk(Vector3 pos, float h)
        {
            int b = verts.Count;
            var col = new Color(0.35f, 0.25f, 0.16f);
            for (int i = 0; i < 8; i++)
            {
                float x = (i & 1) != 0 ? 0.14f : -0.14f;
                float y = (i & 2) != 0 ? h : 0;
                float z = (i & 4) != 0 ? 0.14f : -0.14f;
                verts.Add(pos + new Vector3(x, y, z));
                normals.Add(Vector3.Up);
                colors.Add(col);
            }
            int[] quads = { 1,5,7,3, 0,2,6,4, 4,6,7,5, 0,1,3,2 }; // clockwise from outside
            for (int q = 0; q < 4; q++)
            {
                int a = quads[q * 4], bb = quads[q * 4 + 1],
                    c = quads[q * 4 + 2], d = quads[q * 4 + 3];
                indices.AddRange(new[] { b + a, b + bb, b + c, b + a, b + c, b + d });
            }
        }
        for (int i = 0; i < 46; i++)
        {
            float x = (float)(rng.NextDouble() * 110 - 55);
            float z = (float)(rng.NextDouble() * 110 - 55);
            if (Math.Abs(x) < 13 && Math.Abs(z) < 11) continue; // keep the plot clear
            float s = 0.8f + (float)rng.NextDouble() * 0.9f;
            var pos = new Vector3(x, (float)ground.HeightAt(x, z), z);
            Trunk(pos, 1.1f * s);
            var green = new Color(0.16f, 0.36f + (float)rng.NextDouble() * 0.10f, 0.20f);
            Cone(pos + Vector3.Up * 0.9f * s, 1.5f * s, 2.2f * s, green);
            Cone(pos + Vector3.Up * 2.0f * s, 1.15f * s, 1.9f * s, green);
            Cone(pos + Vector3.Up * 3.0f * s, 0.75f * s, 1.6f * s, green);
        }
        var arrays = new Godot.Collections.Array();
        arrays.Resize((int)Mesh.ArrayType.Max);
        arrays[(int)Mesh.ArrayType.Vertex] = verts.ToArray();
        arrays[(int)Mesh.ArrayType.Normal] = normals.ToArray();
        arrays[(int)Mesh.ArrayType.Color] = colors.ToArray();
        arrays[(int)Mesh.ArrayType.Index] = indices.ToArray();
        var mesh = new ArrayMesh();
        mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
        return new MeshInstance3D
        {
            Mesh = mesh,
            MaterialOverride = new StandardMaterial3D
            {
                VertexColorUseAsAlbedo = true,
                Roughness = 1f,
            },
        };
    }
}
