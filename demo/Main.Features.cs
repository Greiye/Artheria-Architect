// Blueprint, terrain and smooth-roof tools. Main.cs hands clicks and ghost
// updates here first; the tools below answer true when the event was theirs.
using System;
using System.Collections.Generic;
using System.Linq;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private const string BlueprintFolder = "user://blueprints";

    private TerrainRenderer _ground = null!;
    private RoofRenderer _roofs = null!;
    private MeshInstance3D? _trees;
    private long _groundShown = -1;

    private int _roofPitch = 45;
    private double _brushSize = 3;
    private double _brushStrength = 0.5;
    private bool _sculpting;
    private double _flattenTo;
    private (int x, int z)? _rectStart;
    private Hit _rectHit;
    private HashSet<NodeKey>? _structure; // last building pointed at; cleared by any edit

    private readonly SortedDictionary<string, Blueprint> _blueprints = new(StringComparer.OrdinalIgnoreCase);
    private Blueprint.Turned? _turned;
    private ArrayMesh? _turnedMesh;
    private string _turnedKey = "";
    private FileDialog _importDialog = null!;

    private bool IsRectTool => _tool is ToolKind.Roof or ToolKind.CopyBlueprint or ToolKind.Foundation or ToolKind.Cellar;

    private void BuildFeatureNodes()
    {
        _ground = new TerrainRenderer();
        AddChild(_ground);
        _roofs = new RoofRenderer(_renderer.Material);
        AddChild(_roofs);
        ReadBlueprints();
    }

    /// <summary>Bring ground, trees and roofs in line with the world. Runs after
    /// every edit, undo and load; does nothing when they haven't changed.</summary>
    private void SyncFeatures()
    {
        _structure = null;
        _roofs.Sync(_world, _wallsDown);
        if (_groundShown == _world.Terrain.Version) return;
        _groundShown = _world.Terrain.Version;
        _ground.SyncAll(_world.Terrain);
        _trees?.QueueFree();
        _trees = MakeTrees(_world.Terrain);
        AddChild(_trees);
    }

    private void AfterBigEdit()
    {
        _renderer.RebuildAll(_world, HideCut());
        RebuildHitBoxes();
        RefreshStats();
    }

    /// <summary>Lowest cell level a tool may use at a point: the ground's.</summary>
    private int GroundCell(Vector3 p) =>
        (int)Math.Floor(_world.Terrain.HeightAt(p.X, p.Z) / Catalog.Cell + 1e-6);

    private int BaseLevel(Vector3 p) =>
        Math.Max(GroundCell(p), (int)Math.Round(p.Y / Catalog.Cell));

    // ---------- clicks ----------
    private bool FeatureClick(Vector2 screen, Hit hit, bool pressed)
    {
        switch (_tool)
        {
            case ToolKind.Terrain:
                if (pressed)
                {
                    _sculpting = true;
                    _flattenTo = _world.Terrain.HeightAt(hit.Point.X, hit.Point.Z);
                    Sculpt(1 / 60.0); // a click alone does something
                }
                else EndSculpt();
                return true;
            case ToolKind.Blueprint:
                if (pressed) StampAt(hit);
                break;
            case ToolKind.Roof or ToolKind.CopyBlueprint or ToolKind.Foundation or ToolKind.Cellar:
                if (pressed) { _rectStart = GridPoint(hit.Point); _rectHit = hit; }
                else if (_rectStart is { } start)
                {
                    var end = GridPoint(hit.Point);
                    _rectStart = null;
                    FinishRect(start, end);
                }
                break;
            default:
                return false;
        }
        _ghostSig = "";
        UpdateGhost(screen);
        return true;
    }

    private void FinishRect((int x, int z) a, (int x, int z) b)
    {
        bool click = a == b;
        switch (_tool)
        {
            case ToolKind.Roof:
            {
                var roof = click ? RoofFor(_rectHit) : RoofFor(a, b);
                if (roof is null) { _hintLabel.Text = "Click a building, or drag over walls, to put a roof on."; return; }
                int replaced = _world.PlaceRoof(roof);
                if (replaced > 0) AfterBigEdit(); else RefreshStats();
                _hintLabel.Text = $"{(roof.Hip ? "Hip" : "Gable")} roof {_roofPitch}° on." +
                    (replaced > 0 ? $" It replaced {replaced} roof pieces. Undo brings them back." : "");
                return;
            }
            case ToolKind.CopyBlueprint:
            {
                var keys = click ? StructureFor(_rectHit) : _world.NodesInRect(a.x, a.z, b.x, b.z);
                if (keys is null || Blueprint.Make(_world, keys, FreeName(_data.Name)) is not { } bp)
                { _hintLabel.Text = "Nothing to copy there. Click a building or drag over a room."; return; }
                if (!KeepBlueprint(bp)) return;
                Pick(ToolKind.Blueprint, bp.Name);
                _hintLabel.Text = $"Copied \"{bp.Name}\". Click to place it, R turns it.";
                return;
            }
            case ToolKind.Foundation:
            {
                if (a.x == b.x || a.z == b.z) { _hintLabel.Text = "Drag a rectangle for the foundation."; return; }
                ApplyPlace(_world.FoundationKeys(a.x, a.z, b.x, b.z));
                return;
            }
            case ToolKind.Cellar:
            {
                string? problem = _world.DigCellar(a.x, a.z, b.x, b.z, _heightM * 2, _mat);
                if (problem is null) AfterBigEdit();
                _hintLabel.Text = problem ?? $"Cellar dug, {_heightM} m deep. Carve a hole in the floor above and add stairs to get down.";
                return;
            }
        }
    }

    private void StampAt(Hit hit)
    {
        if (Landing(hit) is not { } at) return;
        if (_world.StampProblem(_turned!, at.dx, at.dy, at.dz) is { } problem) { _hintLabel.Text = problem; return; }
        var fell = _world.Stamp(_turned!, at.dx, at.dy, at.dz)!;
        AfterBigEdit();
        _hintLabel.Text = fell.Count == 0 ? $"Placed \"{_toolId}\"."
            : $"Placed \"{_toolId}\", but {fell.Count} parts had no support and fell.";
    }

    private void Sculpt(double seconds)
    {
        var hit = Raycast(_lastMouse, groundOnly: true);
        if (!hit.Has) return;
        bool shift = Input.IsKeyPressed(Key.Shift);
        var (op, layer) = _toolId switch
        {
            "raise" => (shift ? BrushOp.Lower : BrushOp.Raise, 0),
            "lower" => (shift ? BrushOp.Raise : BrushOp.Lower, 0),
            "flatten" => (BrushOp.Flatten, 0),
            "smooth" => (BrushOp.Smooth, 0),
            _ => (BrushOp.Paint, int.Parse(_toolId["paint".Length..])),
        };
        // Metres a second for raise and lower, share of the way for the others.
        double strength = _brushStrength * seconds * (op is BrushOp.Raise or BrushOp.Lower ? 3 : 8);
        if (_world.BrushTerrain(op, hit.Point.X, hit.Point.Z, _brushSize, strength, _flattenTo, layer))
            _ground.SyncAround(_world.Terrain, hit.Point.X, hit.Point.Z, _brushSize);
        _ground.ShowBrush(_world.Terrain, hit.Point.X, hit.Point.Z, _brushSize);
    }

    private void EndSculpt()
    {
        if (!_sculpting) return;
        _sculpting = false;
        int fell = _world.EndTerrainStroke().Count;
        AfterBigEdit();
        if (fell > 0) _hintLabel.Text = $"{fell} parts lost their footing and fell. Undo brings them back.";
        _ghostSig = "";
    }

    /// <summary>Held-button work, and releases that happened over the UI.</summary>
    private void ProcessFeatures(double delta)
    {
        bool held = Input.IsMouseButtonPressed(MouseButton.Left);
        if (_sculpting)
        {
            if (held && !_playMode) Sculpt(Math.Min(delta, 0.05)); else EndSculpt();
        }
        if (_rectStart is not null && !held && ++_rectIdle > 2) CancelFeature();
        else if (held || _rectStart is null) _rectIdle = 0;
    }

    private int _rectIdle;

    private void CancelFeature()
    {
        _rectStart = null;
        _rectIdle = 0;
        _ghostSig = "";
        _renderer.ClearGhost();
        _ground.HideBrush();
    }

    /// <summary>What an export can't carry over, or an empty string.</summary>
    private string ExportNote()
    {
        if (_world.Terrain.IsLevel || !_world.AllNodes().Any()) return "";
        double low = _world.AllNodes().Min(k => k.IsPiece
            ? _world.PieceAabb(_world.Pieces[k.PieceId]).min.Y : _world.BoxOf(k).min.Y);
        return low > -0.6 ? ""
            : $" Note: it goes {-low:0.#} m below ground, and the games stand a building on its lowest point.";
    }

    // ---------- targets ----------
    private HashSet<NodeKey>? StructureFor(Hit hit)
    {
        var key = hit.Key;
        if (key is null && hit.Roof >= 0)
        {
            var r = _world.RoofsWithIndex().First(e => e.index == hit.Roof).roof;
            double c = Catalog.Cell;
            foreach (var k in _world.NodesInRect((int)Math.Round(r.X0 / c), (int)Math.Round(r.Z0 / c),
                         (int)Math.Round(r.X1 / c), (int)Math.Round(r.Z1 / c)))
                if (!k.IsPiece && Math.Abs(_world.BoxOf(k).max.Y - r.Y) < 0.01) { key = k; break; }
        }
        if (key is not { } at) return null;
        if (_structure?.Contains(at) != true) _structure = _world.StructureAt(at);
        return _structure;
    }

    private RoofDef? RoofFor(Hit hit) =>
        StructureFor(hit) is { } keys && _world.RoofOver(keys, _toolId == "hip", _roofPitch, _mat) is { } r
            ? WithRidge(r) : null;

    private RoofDef? RoofFor((int x, int z) a, (int x, int z) b)
    {
        if (Math.Abs(a.x - b.x) < 2 || Math.Abs(a.z - b.z) < 2) return null;
        double c = Catalog.Cell;
        return _world.RoofOver(_world.NodesInRect(a.x, a.z, b.x, b.z), _toolId == "hip", _roofPitch, _mat) is { } r
            ? WithRidge(r with
            {
                X0 = Math.Min(a.x, b.x) * c, X1 = Math.Max(a.x, b.x) * c,
                Z0 = Math.Min(a.z, b.z) * c, Z1 = Math.Max(a.z, b.z) * c,
            })
            : null;
    }

    // R turns the ridge the other way.
    private RoofDef WithRidge(RoofDef r) =>
        !r.Hip && _yawSteps / 6 % 2 == 1 ? r with { RidgeAlongX = !r.AlongX } : r;

    private (int dx, int dy, int dz)? Landing(Hit hit)
    {
        if (!_blueprints.TryGetValue(_toolId, out var bp)) return null;
        int r = (_yawSteps / 6 % 4 + 4) % 4;
        if (_turned is null || _turnedKey != $"{r}|{_toolId}")
        {
            _turned = bp.Turn(r);
            _turnedKey = $"{r}|{_toolId}";
            _turnedMesh = new ArrayMesh();
            foreach (var m in MeshBuilder.BuildAll(_turned.World).Values) ChunkRenderer.ToArrayMesh(m, _turnedMesh);
            var roofs = RoofDef.Mesh(_turned.World.RoofDefs());
            if (!roofs.IsEmpty) ChunkRenderer.ToArrayMesh(roofs, _turnedMesh);
            _renderer.Props.AppendModels(_turned.World, _turnedMesh);
        }
        var t = _turned;
        double c = Catalog.Cell;
        int dx = (int)Math.Floor(hit.Point.X / c) - (int)Math.Floor((t.Fx0 + t.Fx1) / 2.0);
        int dz = (int)Math.Floor(hit.Point.Z / c) - (int)Math.Floor((t.Fz0 + t.Fz1) / 2.0);
        double high = _world.Terrain.RangeOverCells(t.Fx0 + dx, t.Fz0 + dz, t.Fx1 + dx, t.Fz1 + dz).max;
        int level = (int)Math.Ceiling(high / c - 0.1);
        // On top of something built: a block or a floor piece, not the side of a wall.
        if (hit.Key is { IsWall: false } k)
        {
            double top = k.IsPiece ? _world.PieceAabb(_world.Pieces[k.PieceId]).max.Y : _world.BoxOf(k).max.Y;
            if (top - hit.Point.Y < 0.08) level = Math.Max(level, (int)Math.Round(top / c));
        }
        return (dx, level - t.Ground, dz);
    }

    // ---------- ghost ----------
    private string FeatureSig() => $"{_roofPitch}|{_brushSize}|{_rectStart}";

    private bool FeatureGhost(Hit hit)
    {
        if (_tool != ToolKind.Terrain) _ground.HideBrush();
        switch (_tool)
        {
            case ToolKind.Terrain:
                _renderer.ClearGhost();
                _ground.ShowBrush(_world.Terrain, hit.Point.X, hit.Point.Z, _brushSize);
                return true;
            case ToolKind.Blueprint:
                if (Landing(hit) is { } at)
                    _renderer.SetGhostMesh(_turnedMesh!, new Vector3(at.dx, at.dy, at.dz) * 0.5f,
                        _world.StampProblem(_turned!, at.dx, at.dy, at.dz) is null);
                else _renderer.ClearGhost();
                return true;
        }
        if (!IsRectTool) return false;
        var end = GridPoint(hit.Point);
        var start = _rectStart ?? end;
        bool drag = start != end;
        if (_tool == ToolKind.Roof)
        {
            var roof = drag ? RoofFor(start, end) : RoofFor(hit);
            if (roof is not null)
            {
                _renderer.SetGhostMesh(ChunkRenderer.ToArrayMesh(RoofDef.Mesh(new[] { roof })), Vector3.Zero, true);
                return true;
            }
        }
        else if (_tool == ToolKind.CopyBlueprint && !drag)
        {
            if (StructureFor(hit) is { Count: > 0 } keys)
            {
                var box = BoundsOf(keys);
                _renderer.SetGhost(new List<(Vector3, Vector3)> { (box.Position, box.End) }, true);
            }
            else _renderer.ClearGhost();
            return true;
        }
        if (!drag) { _renderer.ClearGhost(); return true; }

        var (lo, hi) = _world.Terrain.RangeOverCells(Math.Min(start.x, end.x), Math.Min(start.z, end.z),
            Math.Max(start.x, end.x), Math.Max(start.z, end.z));
        bool ok = true;
        double bottom = lo, top = hi + 0.1;
        switch (_tool)
        {
            case ToolKind.Foundation:
                ok = start.x != end.x && start.z != end.z;
                top = Math.Floor(hi / Catalog.Cell + 1e-6) * Catalog.Cell + Catalog.Cell;
                break;
            case ToolKind.Cellar:
                ok = Math.Abs(start.x - end.x) >= BuildWorld.MinCellar && Math.Abs(start.z - end.z) >= BuildWorld.MinCellar;
                break;
            case ToolKind.CopyBlueprint: top = hi + 3; break;
            case ToolKind.Roof: ok = false; break; // a rectangle with no walls in it
        }
        const float c = 0.5f;
        _renderer.SetGhost(new List<(Vector3, Vector3)>
        {
            (new Vector3(Math.Min(start.x, end.x) * c, (float)bottom, Math.Min(start.z, end.z) * c),
             new Vector3(Math.Max(start.x, end.x) * c, (float)top, Math.Max(start.z, end.z) * c)),
        }, ok);
        return true;
    }

    private Aabb BoundsOf(IEnumerable<NodeKey> keys)
    {
        Aabb? all = null;
        foreach (var k in keys)
        {
            var (min, max) = k.IsPiece ? _world.PieceAabb(_world.Pieces[k.PieceId]) : _world.BoxOf(k);
            var a = new Aabb(V(min), V(max) - V(min));
            all = all?.Merge(a) ?? a;
        }
        return all ?? new Aabb();
    }

    // ---------- blueprint files ----------
    private static string BlueprintPath(string name) =>
        $"{ProjectSettings.GlobalizePath(BlueprintFolder)}/{name}.blueprint.json";

    private void ReadBlueprints()
    {
        string dir = ProjectSettings.GlobalizePath(BlueprintFolder);
        if (!System.IO.Directory.Exists(dir)) return;
        foreach (string file in System.IO.Directory.GetFiles(dir, "*.blueprint.json"))
            try
            {
                // The file name is the name, so renaming the file renames it here.
                string name = System.IO.Path.GetFileName(file)[..^".blueprint.json".Length];
                var bp = Blueprint.Parse(System.IO.File.ReadAllText(file));
                bp.Name = name;
                _blueprints[name] = bp;
            }
            catch (Exception e) when (e is FormatException or System.IO.IOException or UnauthorizedAccessException)
            {
                GD.PushWarning($"Skipped {file}: {e.Message}");
            }
    }

    private string FreeName(string wanted)
    {
        var bad = System.IO.Path.GetInvalidFileNameChars().Concat("<>:\"/\\|?*").ToHashSet();
        string name = new string(wanted.Where(ch => !bad.Contains(ch)).ToArray()).Trim().TrimEnd('.');
        if (name.Length > 40) name = name[..40].TrimEnd();
        if (name.Length == 0) name = "Blueprint";
        if (!_blueprints.ContainsKey(name)) return name;
        int n = 2;
        while (_blueprints.ContainsKey($"{name} {n}")) n++;
        return $"{name} {n}";
    }

    private bool KeepBlueprint(Blueprint bp)
    {
        try
        {
            System.IO.Directory.CreateDirectory(ProjectSettings.GlobalizePath(BlueprintFolder));
            System.IO.File.WriteAllText(BlueprintPath(bp.Name), bp.ToText());
        }
        catch (Exception e) when (e is System.IO.IOException or UnauthorizedAccessException)
        {
            _hintLabel.Text = $"Could not save the blueprint: {e.Message}";
            return false;
        }
        _blueprints[bp.Name] = bp;
        _turned = null;
        return true;
    }

    private void Pick(ToolKind tool, string id)
    {
        _tool = tool;
        _toolId = id;
        _ghostSig = "";
        RebuildTools();
        RefreshButtonStates();
    }

    private void AddBlueprintButtons()
    {
        _toolGrid.AddChild(MakeBtn("Import...", () => _importDialog.PopupCentered(new Vector2I(800, 520)),
            "Add a blueprint file, also one downloaded from the web version"));
        _toolGrid.AddChild(MakeBtn("Open folder", () =>
        {
            string dir = ProjectSettings.GlobalizePath(BlueprintFolder);
            System.IO.Directory.CreateDirectory(dir);
            OS.ShellOpen(dir);
        }, "The saved blueprint files, to rename or share"));
        var delete = MakeBtn("Delete", () =>
        {
            if (_tool != ToolKind.Blueprint || !_blueprints.ContainsKey(_toolId)) return;
            string name = _toolId;
            if (OS.MoveToTrash(BlueprintPath(name)) != Error.Ok)
            { _hintLabel.Text = $"Could not move \"{name}\" to the trash."; return; }
            _blueprints.Remove(name);
            _renderer.ClearGhost();
            Pick(ToolKind.CopyBlueprint, "copy");
            _hintLabel.Text = $"Moved \"{name}\" to the trash.";
        }, "Move the selected blueprint to the trash");
        delete.Disabled = _tool != ToolKind.Blueprint;
        _toolGrid.AddChild(delete);
    }

    private void BuildImportDialog(CanvasLayer layer)
    {
        _importDialog = new FileDialog
        {
            FileMode = FileDialog.FileModeEnum.OpenFile,
            Access = FileDialog.AccessEnum.Filesystem,
            Filters = new[] { "*.json ; Blueprint" },
        };
        _importDialog.FileSelected += path =>
        {
            try
            {
                var bp = Blueprint.Parse(System.IO.File.ReadAllText(path));
                bp.Name = FreeName(bp.Name);
                if (!KeepBlueprint(bp)) return;
                Pick(ToolKind.Blueprint, bp.Name);
                _hintLabel.Text = $"Imported \"{bp.Name}\". Click to place it, R turns it.";
            }
            catch (Exception e) when (e is FormatException or System.IO.IOException or UnauthorizedAccessException)
            {
                _hintLabel.Text = $"Import failed: {e.Message}";
            }
        };
        layer.AddChild(_importDialog);
    }

    // ---------- demo scene ----------
    /// <summary>--scene=features: a cottage and turned copies of it, a hill
    /// with a house on a foundation, painted paths and an open cellar.</summary>
    private void LoadFeatureDemo()
    {
        _data = new BuildingFileData { Name = "Features", Front = "+z" };
        _world = _data.World;
        for (int i = 0; i < 12; i++) _world.BrushTerrain(BrushOp.Raise, 11, -11, 11, 0.3);
        for (double x = -14; x < 8; x += 0.5)
            _world.BrushTerrain(BrushOp.Paint, x, 2.5 + Math.Sin(x * 0.4), 1.2, 1, layer: 4);
        _world.EndTerrainStroke();

        _world.Place(BuilderOps.RoomKeys(-28, -6, -16, 2, 1, 5, thin: true), "plaster");
        _world.Carve(BuilderOps.WallRunKeys(-23, 2, -21, 2, 1, 4, thin: true));
        _world.PlaceDecor(BuilderOps.DecorJson("bed", new Vec3(-13, 0.5, -2), 0));
        var home = _world.StructureAt(NodeKey.Cell(-20, 0, 0));
        _world.PlaceRoof(_world.RoofOver(home, false, 45, "thatch")!);
        var bp = Blueprint.Make(_world, home, "Cottage")!;
        foreach (var (turn, x, z) in new[] { (1, -10, -10), (2, -28, 12), (3, -8, 10) })
        {
            var t = bp.Turn(turn);
            _world.Stamp(t, x - t.Fx0, -t.Ground, z - t.Fz0);
        }
        _world.Place(_world.FoundationKeys(16, -30, 30, -18), "stone");
        int top = _world.Cells.Keys.Select(BuildWorld.UnK).Where(c => c.x is >= 16 and < 30 && c.z is >= -30 and < -18).Max(c => c.y) + 1;
        _world.Place(BuilderOps.RoomKeys(17, -29, 29, -19, top, 6, thin: true), "wood");
        _world.PlaceRoof(_world.RoofOver(_world.NodesInRect(17, -29, 29, -19).Where(k => k.IsWall), true, 45, "brick")!);
        _world.DigCellar(8, 6, 20, 16, 6, "stone");
        _target = new Vector3(0, 1.5f, -1);
        _dist = 34f;
        _yaw = 0.35f;
        _pitch = 0.7f;
        AfterLoad();
    }
}
