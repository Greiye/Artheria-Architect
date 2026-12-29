// Machines tab: draws the parts in core/MachineCatalog.cs as live nodes,
// runs core/LogicSim.cs, and holds the place / link / adjust / use tools.
// Per frame it only steps the sim (idle circuits evaluate nothing) and
// turns doors that are part-way; lamps and link colours change only when a
// signal does. All links share one MultiMesh draw call.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private LogicSim? _sim;
    private int _simShown = -1;
    private Node3D? _machineRoot;
    private readonly List<(int id, MeshInstance3D lamp)> _lamps = new();
    private readonly List<(int id, Node3D node, MachineKind kind)> _movers = new();
    private readonly List<(int id, Node3D arm)> _levers = new();
    private readonly List<(int id, Vec3 min, Vec3 max)> _plates = new();
    private readonly Dictionary<int, Vector3> _linkPoints = new();
    private MultiMeshInstance3D? _linkView;
    private MeshInstance3D? _linkPreview;
    private int _linkFrom;
    private readonly Dictionary<Color, StandardMaterial3D> _machineMats = new();
    private StandardMaterial3D? _lampOn, _lampOff;

    private static readonly Color Wood = new(0.42f, 0.28f, 0.16f), Iron = new(0.23f, 0.24f, 0.27f),
        Slate = new(0.36f, 0.38f, 0.42f), Brass = new(0.74f, 0.58f, 0.28f);

    private bool MachinesView => _tab == "Machines" && !_playMode;

    private MeshInstance3D Part(Node3D parent, Vector3 size, Vector3 pos, Color col)
    {
        if (!_machineMats.TryGetValue(col, out var mat))
            _machineMats[col] = mat = new StandardMaterial3D { AlbedoColor = col, Roughness = 0.85f };
        var m = new MeshInstance3D { Mesh = new BoxMesh { Size = size }, Position = pos, MaterialOverride = mat };
        parent.AddChild(m);
        return m;
    }

    private static AnimatableBody3D Solid(Vector3 size, Vector3 centre)
    {
        var body = new AnimatableBody3D { SyncToPhysics = false, CollisionLayer = 1, CollisionMask = 0 };
        body.AddChild(new CollisionShape3D { Shape = new BoxShape3D { Size = size }, Position = centre });
        return body;
    }

    private static string GateLabel(string type, JsonObject json, double time)
    {
        bool inv = json["inv"] is JsonValue v && v.TryGetValue<bool>(out var b) && b;
        string name = (MachineCatalog.Parts[type].Kind, inv) switch
        {
            (MachineKind.And, false) => "AND", (MachineKind.And, true) => "NAND",
            (MachineKind.Or, false) => "OR", (MachineKind.Or, true) => "NOR",
            (MachineKind.Xor, false) => "XOR", (MachineKind.Xor, true) => "XNOR",
            (MachineKind.Not, false) => "NOT", (MachineKind.Not, true) => "OR",
            (MachineKind.NightSensor, false) => "NIGHT", (MachineKind.NightSensor, true) => "DAY",
            var (kind, _) => kind.ToString().ToUpperInvariant() + (inv ? " INV" : ""),
        };
        return MachineCatalog.Parts[type].Timed ? $"{name}\n{time:0.##} s" : name;
    }

    /// <summary>Rebuild the sim and part nodes after an edit, undo or load.
    /// Running timers and half-open doors carry over.</summary>
    private void RebuildMachines()
    {
        _sim = new LogicSim(_world, _segment >= 8, _sim);
        _simShown = -1;
        _machineRoot?.QueueFree();
        _machineRoot = new Node3D { Name = "Machines" };
        AddChild(_machineRoot);
        _lamps.Clear(); _movers.Clear(); _levers.Clear(); _plates.Clear(); _linkPoints.Clear();
        foreach (var n in _world.Decor)
        {
            if (n is not JsonObject d || d["id"] is null || MachineCatalog.TypeOf(d) is not { } type
                || MeshBuilder.DecorBounds(d) is not { } b) continue;
            int id = d["id"]!.GetValue<int>();
            if (MachineCatalog.IsLight(type) || MachineCatalog.Parts.ContainsKey(type))
                _linkPoints[id] = (V(b.min) + V(b.max)) / 2;
            if (!MachineCatalog.Parts.TryGetValue(type, out var def)) continue;
            var root = new Node3D
            {
                Position = new Vector3((float)((b.min.X + b.max.X) / 2), (float)b.min.Y,
                                       (float)((b.min.Z + b.max.Z) / 2)),
                Rotation = new Vector3(0, (float)(d["yaw"]?.GetValue<double>() ?? 0), 0),
                Visible = HideCut() is not { } cut || b.min.Y < cut,
            };
            _machineRoot.AddChild(root);
            BuildPart(root, id, type, def, d, b.min, b.max);
        }
        BuildLinkView();
        if (_linkFrom != 0 && !_linkPoints.ContainsKey(_linkFrom)) _linkFrom = 0;
        ShowSignals();
    }

    private void BuildPart(Node3D root, int id, string type, MachineDef def, JsonObject json, Vec3 min, Vec3 max)
    {
        float w = (float)def.W, h = (float)def.H, dp = (float)def.D;
        switch (def.Kind)
        {
            case MachineKind.Door:
            {
                // Hinge on the left edge; the leaf swings towards the front.
                var leaf = Solid(new Vector3(w - 0.04f, h - 0.02f, 0.08f), new Vector3(w / 2 - 0.02f, h / 2, 0));
                leaf.Position = new Vector3(-w / 2 + 0.02f, 0, 0);
                for (int i = 0; i < 4; i++)
                    Part(leaf, new Vector3(0.23f, h - 0.02f, 0.06f), new Vector3(0.12f + i * 0.24f, h / 2, 0), Wood);
                foreach (float y in new[] { 0.35f, h - 0.35f })
                    Part(leaf, new Vector3(w - 0.08f, 0.08f, 0.09f), new Vector3(w / 2 - 0.02f, y, 0), Iron);
                Part(leaf, new Vector3(0.05f, 0.14f, 0.16f), new Vector3(w - 0.14f, 1, 0), Brass);
                root.AddChild(leaf);
                _movers.Add((id, leaf, def.Kind));
                return;
            }
            case MachineKind.Portcullis:
            {
                var grid = Solid(new Vector3(w - 0.04f, h - 0.02f, dp), new Vector3(0, h / 2, 0));
                for (int i = 0; i < 7; i++)
                    Part(grid, new Vector3(0.07f, h - 0.02f, 0.07f), new Vector3((i - 3) * (w - 0.12f) / 6, h / 2, 0), Iron);
                for (int i = 0; i < 5; i++)
                    Part(grid, new Vector3(w - 0.04f, 0.07f, 0.1f), new Vector3(0, 0.35f + i * (h - 0.6f) / 4, 0), Iron);
                root.AddChild(grid);
                _movers.Add((id, grid, def.Kind));
                return;
            }
            case MachineKind.Plate:
                _plates.Add((id, min, max));
                Part(root, new Vector3(w, h * 0.6f, dp), new Vector3(0, h * 0.3f, 0), Slate);
                Part(root, new Vector3(w * 0.8f, h * 0.4f, dp * 0.8f), new Vector3(0, h * 0.8f, 0), Iron);
                break;
            case MachineKind.Lever:
            {
                Part(root, new Vector3(w * 0.6f, h, dp * 0.4f), new Vector3(0, h / 2, -dp * 0.3f), Iron);
                var arm = new Node3D { Position = new Vector3(0, h / 2, -dp * 0.1f) };
                Part(arm, new Vector3(0.05f, 0.05f, 0.3f), new Vector3(0, 0, 0.15f), Wood);
                Part(arm, new Vector3(0.08f, 0.08f, 0.08f), new Vector3(0, 0, 0.3f), Brass);
                root.AddChild(arm);
                _levers.Add((id, arm));
                break;
            }
            case MachineKind.Button:
                Part(root, new Vector3(w, h, dp * 0.5f), new Vector3(0, h / 2, -dp * 0.25f), Slate);
                Part(root, new Vector3(w * 0.5f, h * 0.5f, dp * 0.5f), new Vector3(0, h / 2, dp * 0.2f), Brass);
                break;
            default:
                Part(root, new Vector3(w, h, dp), new Vector3(0, h / 2, 0),
                    def.Kind == MachineKind.NightSensor ? Slate : Wood);
                Part(root, new Vector3(w - 0.06f, h - 0.06f, dp + 0.01f), new Vector3(0, h / 2, 0), Iron);
                root.AddChild(new Label3D
                {
                    Text = GateLabel(type, json, _sim!.TimeOf(id)),
                    FontSize = 48, PixelSize = 0.0019f, OutlineSize = 0, Modulate = Colors.White,
                    Position = new Vector3(0, h * 0.42f, dp / 2 + 0.012f),
                });
                break;
        }
        var lamp = Part(root, new Vector3(0.07f, 0.05f, 0.03f), def.Kind == MachineKind.Plate
            ? new Vector3(0, h, dp * 0.46f) : new Vector3(0, h - 0.05f, dp / 2 + 0.01f), Iron);
        _lamps.Add((id, lamp));
    }

    // ---------- links ----------
    private static Transform3D Between(Vector3 a, Vector3 b, float radius)
    {
        Vector3 y = b - a;
        if (y.LengthSquared() < 1e-6f) y = Vector3.Up * 0.01f;
        Vector3 dir = y.Normalized();
        Vector3 x = dir.Cross(Mathf.Abs(dir.Y) > 0.9f ? Vector3.Right : Vector3.Up).Normalized();
        return new Transform3D(new Basis(x * radius, y, x.Cross(dir) * radius), (a + b) / 2);
    }

    /// <summary>Links taper towards the part they feed.</summary>
    private static CylinderMesh LinkMesh() => new()
        { BottomRadius = 1, TopRadius = 0.15f, Height = 1, RadialSegments = 6, Rings = 1 };

    private static StandardMaterial3D LinkMaterial() => new()
    {
        ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded,
        VertexColorUseAsAlbedo = true, NoDepthTest = true, RenderPriority = 10,
    };

    private void BuildLinkView()
    {
        if (_linkView is null)
        {
            _linkView = new MultiMeshInstance3D
            {
                MaterialOverride = LinkMaterial(), CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
                Multimesh = new MultiMesh
                {
                    TransformFormat = MultiMesh.TransformFormatEnum.Transform3D,
                    UseColors = true, Mesh = LinkMesh(),
                },
            };
            AddChild(_linkView);
            var mat = LinkMaterial();
            mat.AlbedoColor = Accent;
            _linkPreview = new MeshInstance3D
            {
                Mesh = LinkMesh(), MaterialOverride = mat, Visible = false,
                CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
            };
            AddChild(_linkPreview);
        }
        var mm = _linkView.Multimesh;
        mm.InstanceCount = _world.Links.Count;
        for (int i = 0; i < _world.Links.Count; i++)
        {
            var l = _world.Links[i];
            mm.SetInstanceTransform(i, Between(_linkPoints[l.From], _linkPoints[l.To], 0.045f));
        }
    }

    /// <summary>Push signal changes to lamps, levers, link colours and torches.</summary>
    private void ShowSignals()
    {
        if (_sim is null || _simShown == _sim.Version) return;
        _simShown = _sim.Version;
        _lampOn ??= new StandardMaterial3D
        {
            AlbedoColor = Accent, EmissionEnabled = true, Emission = Accent, EmissionEnergyMultiplier = 2.5f,
        };
        _lampOff ??= new StandardMaterial3D { AlbedoColor = new Color(0.10f, 0.12f, 0.13f) };
        foreach (var (id, lamp) in _lamps) lamp.MaterialOverride = _sim.Signal(id) ? _lampOn : _lampOff;
        foreach (var (id, arm) in _levers)
            arm.Rotation = new Vector3(Mathf.DegToRad(_sim.Signal(id) ? 40 : -40), 0, 0);
        for (int i = 0; i < _world.Links.Count; i++)
        {
            var l = _world.Links[i];
            bool on = _sim.Signal(l.From), reset = l.Port == "reset";
            _linkView!.Multimesh.SetInstanceColor(i, on
                ? reset ? new Color(1f, 0.55f, 0.2f) : new Color(0.25f, 1f, 0.9f)
                : reset ? new Color(0.45f, 0.30f, 0.18f) : new Color(0.28f, 0.36f, 0.38f));
        }
        UpdateFlameVisibility();
    }

    // ---------- per frame ----------
    private void ProcessMachines(double delta)
    {
        if (_sim is null) return;
        _linkView!.Visible = MachinesView;
        if (_tool != ToolKind.Link || !MachinesView) { _linkFrom = 0; _linkPreview!.Visible = false; }
        if (_sim.Count == 0) return;
        _sim.SetNight(_segment >= 8);
        foreach (var (id, min, max) in _plates)
            _sim.SetPressed(id, SomeoneIn(min - new Vec3(0.1, 0.2, 0.1), max + new Vec3(0.1, 0.3, 0.1)));
        foreach (var (id, _, _) in _movers)
        {
            var (min, max) = _sim.ClearZone(id);
            _sim.SetBlocked(id, SomeoneIn(min - new Vec3(0, 0.2, 0), max));
        }
        _sim.Update(delta);
        foreach (var (id, node, kind) in _movers)
        {
            float open = (float)_sim.Openness(id);
            if (kind == MachineKind.Door)
            {
                var r = new Vector3(0, -open * Mathf.Pi / 2, 0);
                if (node.Rotation != r) node.Rotation = r;
            }
            else
            {
                var p = new Vector3(0, open * 2.6f, 0);
                if (node.Position != p) node.Position = p;
            }
        }
        ShowSignals();
    }

    /// <summary>Are the player's or the pawn's feet inside this box?</summary>
    private bool SomeoneIn(Vec3 min, Vec3 max)
    {
        bool In(Vector3 p) => p.X >= min.X && p.X <= max.X && p.Y >= min.Y && p.Y <= max.Y
                              && p.Z >= min.Z && p.Z <= max.Z;
        return In(_pawn.Position) || (_playMode && In(_player.Position));
    }

    // ---------- tools ----------
    /// <summary>Where the current part would go: flat on the wall face under
    /// the cursor, or standing on the floor with the R rotation.</summary>
    private (JsonObject json, bool valid) MachineTarget(Hit hit, Vector2 screen)
    {
        var def = MachineCatalog.Parts[_toolId];
        Vector3 point = hit.Point, normal = hit.Normal;
        if (hit.Key is { } k)
        {
            // Raycast marches in 5 cm steps; get the exact face it entered.
            var (lo, hi) = k.IsPiece ? _world.PieceAabb(_world.Pieces[k.PieceId]) : _world.BoxOf(k);
            Vector3 o = _camera.ProjectRayOrigin(screen), dir = _camera.ProjectRayNormal(screen);
            if (RayBox(o, dir, V(lo), V(hi), out float t, out var n)) { point = o + dir * t; normal = n; }
        }
        bool onWall = Mathf.Abs(normal.Y) < 0.5f;
        double snap = def.Moves ? 0.5 : 0.25;
        double S(double v) => Math.Round(v / snap) * snap;
        JsonObject json;
        if (onWall)
        {
            bool alongX = Mathf.Abs(normal.Z) > 0.5f;
            var pos = new Vec3(alongX ? S(point.X) : point.X,
                Math.Max(GroundBy(point + normal * 0.1f), Math.Round(point.Y / 0.25) * 0.25 - def.H / 2), alongX ? point.Z : S(point.Z));
            json = MachineCatalog.PartJson(_toolId, pos, Math.Atan2(normal.X, normal.Z), onWall: true);
        }
        else
            json = MachineCatalog.PartJson(_toolId,
                new Vec3(S(point.X), hit.Ground ? _world.Terrain.HeightAt(S(point.X), S(point.Z)) : point.Y,
                    S(point.Z)) + _nudge,
                _yawSteps * BuildWorld.StepRad);
        bool valid = !(onWall && def.FloorOnly) && normal.Y > -0.5f && _world.Mounted(json);
        var (min, max, _) = MeshBuilder.DecorBounds(json)!.Value;
        foreach (var n in _world.Decor)
            if (MachineCatalog.DefOf(n) is not null && MeshBuilder.DecorBounds(n) is { } b
                && min.X < b.max.X - 0.01 && max.X > b.min.X + 0.01 && min.Y < b.max.Y - 0.01
                && max.Y > b.min.Y + 0.01 && min.Z < b.max.Z - 0.01 && max.Z > b.min.Z + 0.01)
                valid = false;
        return (json, valid);
    }

    private double GroundBy(Vector3 p) => _world.Terrain.HeightAt(p.X, p.Z);

    private void MachineGhost(Hit hit, Vector2 screen)
    {
        if (_tool == ToolKind.Machine)
        {
            var (json, valid) = MachineTarget(hit, screen);
            var b = MeshBuilder.DecorBounds(json)!.Value;
            _renderer.SetGhost(new List<(Vector3, Vector3)> { (V(b.min), V(b.max)) }, valid);
            return;
        }
        bool over = hit.DecorId > 0 && _linkPoints.ContainsKey(hit.DecorId);
        if (over)
        {
            var box = _hitBoxes.First(h => h.decorId == hit.DecorId);
            bool ok = _tool switch
            {
                ToolKind.Link => _linkFrom == 0 ? SendsSignal(hit.DecorId)
                    : hit.DecorId == _linkFrom || _world.LinkProblem(_linkFrom, hit.DecorId) is null,
                ToolKind.Use => IsUsable(hit.DecorId),
                _ => SendsSignal(hit.DecorId),
            };
            Vector3 pad = Vector3.One * 0.03f;
            if (ok || _linkFrom != 0)
                _renderer.SetGhost(new List<(Vector3, Vector3)> { (box.min - pad, box.max + pad) }, ok);
            else _renderer.ClearGhost();
        }
        else _renderer.ClearGhost();
        if (_linkPreview is not null)
        {
            _linkPreview.Visible = _tool == ToolKind.Link && _linkFrom != 0;
            if (_linkPreview.Visible)
                _linkPreview.Transform = Between(_linkPoints[_linkFrom],
                    over ? _linkPoints[hit.DecorId] : hit.Point, 0.045f);
        }
    }

    private JsonObject? DecorOf(int id) =>
        _world.Decor.OfType<JsonObject>().FirstOrDefault(d => d["id"]?.GetValue<int>() == id);
    private bool SendsSignal(int id) => MachineCatalog.DefOf(DecorOf(id))?.HasOutput == true;
    private bool IsUsable(int id) => MachineCatalog.DefOf(DecorOf(id))?.Usable == true;
    private string PartName(int id) => MachineCatalog.TypeOf(DecorOf(id)) is { } t
        ? MachineCatalog.Parts.TryGetValue(t, out var d) ? d.Name : BuilderCatalog.Decor[t].Name : "part";

    /// <summary>Handles the machine tools; false = some other tool is active.</summary>
    private bool ClickMachineTool(Hit hit, Vector2 screen, bool pressed)
    {
        if (_tool is not (ToolKind.Machine or ToolKind.Link or ToolKind.Adjust or ToolKind.Use)) return false;
        int id = hit.DecorId;
        if (_tool == ToolKind.Link) ClickLink(id, pressed);
        else if (pressed && _tool == ToolKind.Machine)
        {
            var (json, valid) = MachineTarget(hit, screen);
            if (valid)
            {
                _world.PlaceDecor(json);
                _nudge = new Vec3(0, 0, 0);
                RebuildHitBoxes();
                RefreshStats();
            }
            else _hintLabel.Text = MachineCatalog.Parts[_toolId].FloorOnly
                ? "This part stands on the floor and needs free space."
                : "This part needs a wall or floor behind it and free space.";
        }
        else if (pressed && _tool == ToolKind.Use)
        {
            if (id > 0 && _sim!.Use(id)) _hintLabel.Text = $"Used {PartName(id)}.";
        }
        else if (pressed && _tool == ToolKind.Adjust && id > 0) AdjustPart(id, Input.IsKeyPressed(Key.Shift));
        _ghostSig = "";
        UpdateGhost(screen);
        return true;
    }

    // Drag from one part to the next, or click one and then the other.
    private void ClickLink(int id, bool pressed)
    {
        bool part = id > 0 && _linkPoints.ContainsKey(id);
        if (_linkFrom == 0)
        {
            if (!pressed || !part) return;
            if (SendsSignal(id))
            {
                _linkFrom = id;
                _hintLabel.Text = $"From {PartName(id)}: now pick the part it should drive. Esc cancels.";
            }
            else _hintLabel.Text = $"{PartName(id)} sends no signal. Start from a lever, sensor or gate.";
            return;
        }
        if (id == _linkFrom) return; // the release of the first click
        if (!part) { if (pressed) { _linkFrom = 0; _hintLabel.Text = "Link cancelled."; } return; }
        int from = _linkFrom;
        _linkFrom = 0;
        if (_world.LinkProblem(from, id) is { } why) { _hintLabel.Text = why + "."; return; }
        bool latch = MachineCatalog.DefOf(DecorOf(id))?.Kind == MachineKind.Latch;
        string what = _world.CycleLink(from, id) switch
        {
            null => "Link removed", "reset" => "Linked to reset", _ => latch ? "Linked to set" : "Linked",
        };
        _hintLabel.Text = $"{what}: {PartName(from)} to {PartName(id)}. " +
            (latch ? "Link again to step through set, reset, none." : "Link again to remove.");
        RefreshStats();
    }

    private void AdjustPart(int id, bool shift)
    {
        if (DecorOf(id) is not { } d || MachineCatalog.DefOf(d) is not { HasOutput: true } def)
        {
            _hintLabel.Text = "Nothing to adjust on that part.";
            return;
        }
        if (def.Timed && !shift)
        {
            double t = MachineCatalog.NextTime(_sim!.TimeOf(id));
            _world.SetDecorField(id, "time", t);
            _hintLabel.Text = $"{def.Name}: {t:0.##} s. Shift+click inverts it.";
        }
        else
        {
            bool inv = !(d["inv"] is JsonValue v && v.TryGetValue<bool>(out var b) && b);
            _world.SetDecorField(id, "inv", inv ? JsonValue.Create(true) : null);
            _hintLabel.Text = $"{def.Name}: output {(inv ? "inverted" : "normal")}.";
        }
        RefreshStats();
    }

    /// <summary>Play mode E: use the nearest lever or button within reach.</summary>
    private bool UseNearestMachine()
    {
        if (_sim is null) return false;
        Vector3 chest = _player.Position + Vector3.Up * 1.2f;
        int best = 0;
        float reach = 1.8f;
        foreach (var (id, p) in _linkPoints)
            if (IsUsable(id) && p.DistanceTo(chest) is var dist && dist < reach) { reach = dist; best = id; }
        if (best == 0 || !_sim.Use(best)) return false;
        _hintLabel.Text = $"Used {PartName(best)}.";
        return true;
    }

    // ---------- demo ----------
    private void LoadGatehouse()
    {
        if (_playMode) TogglePlayMode();
        _data = new BuildingFileData { Name = "Gatehouse", Front = "+z" };
        _world = _data.World;
        _world.Place(BuilderOps.WallRunKeys(-10, 0, 12, 0, 0, 12, thin: false), "stone");
        _world.Carve(BuilderOps.WallRunKeys(-2, 0, 2, 0, 0, 6, thin: false));
        _world.Carve(BuilderOps.WallRunKeys(6, 0, 8, 0, 0, 4, thin: false));
        int Wall(string type, double x, double y) => _world.PlaceDecor(MachineCatalog.PartJson(type,
            new Vec3(x, y - MachineCatalog.Parts[type].H / 2, 0.5), 0, onWall: true));
        // Both levers raise the portcullis; the plate inside lets anyone out.
        int left = Wall("logic_lever", -1.5, 1.25), right = Wall("logic_lever", 1.5, 1.25);
        int and = Wall("logic_and", -1.5, 2.25), or = Wall("logic_or", -1.5, 3.25);
        int plate = _world.PlaceDecor(MachineCatalog.PartJson("logic_plate", new Vec3(0, 0, -1.5), 0));
        int gate = _world.PlaceDecor(MachineCatalog.PartJson("mech_portcullis", new Vec3(0, 0, 0.25), 0));
        // Side door: the button holds it open for 5 seconds.
        int button = Wall("logic_button", 4.25, 1.25);
        _world.SetDecorField(button, "time", 5.0);
        int door = _world.PlaceDecor(MachineCatalog.PartJson("mech_door", new Vec3(3.5, 0, 0.25), 0));
        // Torches light themselves at night.
        int night = Wall("logic_night", 2.25, 3.5);
        int t1 = _world.PlaceDecor(BuilderOps.DecorJson("torch", new Vec3(-2.25, 2, 0.5), 0));
        int t2 = _world.PlaceDecor(BuilderOps.DecorJson("torch", new Vec3(2.25, 2, 0.5), 0));
        foreach (var (a, b) in new[]
                 { (left, and), (right, and), (and, or), (plate, or), (or, gate), (button, door), (night, t1), (night, t2) })
            _world.CycleLink(a, b);
        _tab = "Machines";
        _tool = ToolKind.Use; _toolId = "use";
        _hintLabel.Text = "Click both levers to raise the gate. Or press Play and use E.";
        RebuildTools();
        RefreshButtonStates();
        _target = new Vector3(0.5f, 2f, 0);
        _dist = 13f; _yaw = 0.35f; _pitch = 0.3f;
        _pawn.Position = new Vector3(-4, 0, 3);
        AfterLoad();
        _playStart = new Vector3(-1.5f, 0.1f, 1.8f); // outside, by the left lever
    }
}
