// Building pawn + Dawnwalker segment clock demo: the pawn lives in the
// building using furniture stations (core/Stations.cs). Segment table:
// cook/eat/storage/cook/eat by day, sleep at night. Idle auto-maintain:
// 8 s without input (toggle, default on) and the pawn seeks the current
// segment's station; any input cancels an auto-seek. It walks the shortest
// way over core/NavGrid.cs: through doors, up stairs, around furniture.
// Edits and machine doors rebuild the grid a moment later, so a walk in
// progress re-routes.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private Node3D _pawn = null!;
    private Label _segmentLabel = null!;
    private Label _stationLabel = null!;
    private int _segment;               // 0-7 day, 8-15 night
    private readonly List<Vector3> _pawnPath = new(); // corners still ahead
    private NavGrid? _nav;              // null = the building changed
    private HashSet<int> _navShut = new(); // machine doors _nav treats as shut
    private double _sinceEdit;
    private float _pawnFloor = 0.5f;    // height of the floor under it
    private readonly List<string> _cutOff = new(); // stations it can't walk to
    private MeshInstance3D _pathLine = null!;
    private Station? _pawnStation;
    private bool _pawnAutoSeek;
    private bool _autoMaintain = true;
    private double _idleSeconds;
    private double _pawnBob;
    private CharacterBody3D _player = null!;
    private CollisionShape3D _playerCollision = null!;
    private Node3D _heldProp = null!;
    private string? _heldPropType;
    private JsonObject? _playSnapshot;
    private Vector3 _playHomeTarget;
    private float _playHomeDist, _playHomeYaw, _playHomePitch;
    private string? _builderHintBeforePlay;
    private bool _playMode;
    private static readonly Vector3 DefaultPlayStart = new(0, 0.5f, 0.6f);
    private Vector3 _playStart = DefaultPlayStart;
    private bool _jumpRequested;

    private void BuildPlayer()
    {
        _player = new CharacterBody3D
        {
            Position = new Vector3(0, 0.5f, 0.6f),
            CollisionLayer = 1,
            CollisionMask = 1,
            Visible = false,
        };
        _player.AddChild(new MeshInstance3D
        {
            Mesh = new CapsuleMesh { Radius = 0.3f, Height = 1.7f },
            Position = new Vector3(0, 0.85f, 0),
            MaterialOverride = new StandardMaterial3D
            {
                AlbedoColor = new Color(0.15f, 0.72f, 0.68f),
                Roughness = 0.8f,
            },
        });
        _playerCollision = new CollisionShape3D
        {
            Name = "PlayerCollision",
            Shape = new CapsuleShape3D { Radius = 0.3f, Height = 1.7f },
            Position = new Vector3(0, 0.85f, 0),
            Disabled = true,
        };
        _player.AddChild(_playerCollision);
        _heldProp = new Node3D
        {
            Position = new Vector3(0, 1.2f, -0.65f),
            Visible = false,
        };
        _player.AddChild(_heldProp);
        AddChild(_player);
    }

    private void TogglePlayMode()
    {
        if (!_playMode)
        {
            _playSnapshot = _world.Serialize();
            _playHomeTarget = _target;
            _playHomeDist = _dist;
            _playHomeYaw = _yaw;
            _playHomePitch = _pitch;
            _builderHintBeforePlay = _hintLabel.Text;
            GetViewport().GuiReleaseFocus();
            _playMode = true;
            _player.Position = _playStart with { Y = Math.Max(_playStart.Y,
                (float)_world.Terrain.HeightAt(_playStart.X, _playStart.Z) + 0.05f) };
            _player.Velocity = Vector3.Zero;
            _player.Visible = true;
            _playerCollision.Disabled = false;
            _heldProp.Visible = false;
            _heldPropType = null;
            _dist = 12;
            _target = _player.Position + Vector3.Up;
            _playButton.Text = "Stop";
            _hintLabel.Text = "Play: WASD move · Shift sprint · Space jump · E use or pick/drop · Esc return to build";
            _renderer.ClearGhost();
            _ghostSig = "";
            UpdateCamera();
            return;
        }

        _playMode = false;
        _player.Visible = false;
        _playerCollision.Disabled = true;
        _player.Velocity = Vector3.Zero;
        _jumpRequested = false;
        _heldProp.Visible = false;
        _heldPropType = null;
        if (_playSnapshot is { } snapshot)
        {
            _world.Load(snapshot);
            _playSnapshot = null;
            _renderer.RebuildAll(_world, HideCut());
            RebuildHitBoxes();
        }
        _target = _playHomeTarget;
        _dist = _playHomeDist;
        _yaw = _playHomeYaw;
        _pitch = _playHomePitch;
        _playButton.Text = "Play";
        _hintLabel.Text = _builderHintBeforePlay ?? "Drag between grid points to draw a wall. R rotates.";
        _builderHintBeforePlay = null;
        UpdateCamera();
        RefreshStats();
        SeekSegmentStation(auto: false);
        RefreshGhost();
    }

    private void TogglePickupDrop()
    {
        if (_heldPropType is null)
        {
            var position = _player.Position;
            var item = BuilderOps.NearestPickupableDecor(_world.Decor,
                new Vec3(position.X, position.Y, position.Z), 2.0);
            if (item is null)
            {
                _hintLabel.Text = "No pickupable prop within 2 m. Move near a candle, mug, book or plant and press E.";
                return;
            }
            if (!_world.RemoveDecor(item.Id))
            {
                _hintLabel.Text = "That prop could not be picked up.";
                return;
            }
            _heldPropType = item.Type;
            var def = BuilderCatalog.Decor[item.Type];
            _renderer.Props.FillWithModel(_heldProp, item.Type);
            _heldProp.Visible = true;
            RebuildDecorAt(item.Position);
            _hintLabel.Text = $"Picked up {def.Name}. Press E to drop it while standing.";
            return;
        }

        if (!_player.IsOnFloor())
        {
            _hintLabel.Text = "Land before dropping the prop.";
            return;
        }
        Vector3 forward = new(-Mathf.Sin(_player.Rotation.Y), 0,
                             -Mathf.Cos(_player.Rotation.Y));
        var drop = _player.Position + forward * 0.9f;
        string type = _heldPropType;
        _world.PlaceDecor(BuilderOps.DecorJson(type,
            new Vec3(drop.X, _player.Position.Y, drop.Z), 0));
        _heldPropType = null;
        _heldProp.Visible = false;
        RebuildDecorAt(new Vec3(drop.X, drop.Y, drop.Z));
        _hintLabel.Text = "Dropped prop. Press E near another small prop to pick it up.";
    }

    private void RebuildDecorAt(Vec3 position)
    {
        _renderer.RebuildChunks(_world,
            MeshBuilder.ChunksForBox(position - new Vec3(2, 0, 2),
                                     position + new Vec3(2, 2, 2)), HideCut());
        RebuildHitBoxes();
        RefreshStats();
    }

    public override void _PhysicsProcess(double delta)
    {
        if (!_playMode) return;
        Vector3 forward = new(-Mathf.Sin(_yaw), 0, -Mathf.Cos(_yaw));
        Vector3 right = new(Mathf.Cos(_yaw), 0, -Mathf.Sin(_yaw));
        Vector3 move = Vector3.Zero;
        if (Input.IsKeyPressed(Key.W)) move += forward;
        if (Input.IsKeyPressed(Key.S)) move -= forward;
        if (Input.IsKeyPressed(Key.D)) move += right;
        if (Input.IsKeyPressed(Key.A)) move -= right;
        if (move.LengthSquared() > 1) move = move.Normalized();

        Vector3 velocity = _player.Velocity;
        float speed = Input.IsKeyPressed(Key.Shift) ? 7.5f : 4.5f;
        velocity.X = move.X * speed;
        velocity.Z = move.Z * speed;
        velocity.Y -= 18f * (float)delta;
        if (_jumpRequested && _player.IsOnFloor()) velocity.Y = 5.5f;
        _jumpRequested = false;
        _player.Velocity = velocity;
        _player.MoveAndSlide();
        if (move.LengthSquared() > 0.001f)
            _player.Rotation = new Vector3(0, Mathf.Atan2(-move.X, -move.Z), 0);
        _target = _player.Position + Vector3.Up;
        UpdateCamera();
    }

    private void BuildPawn()
    {
        _pawn = new Node3D { Position = new Vector3(0, 0.5f, 2.2f) };
        var body = new MeshInstance3D
        {
            Mesh = new CapsuleMesh { Radius = 0.3f, Height = 1.7f },
            Position = new Vector3(0, 0.85f, 0),
            MaterialOverride = new StandardMaterial3D
            {
                AlbedoColor = new Color(0.25f, 0.55f, 0.85f), Roughness = 0.8f,
            },
        };
        _pawn.AddChild(body);
        // Nose cone so facing reads in captures.
        var nose = new MeshInstance3D
        {
            Mesh = new CylinderMesh
            {
                TopRadius = 0f, BottomRadius = 0.12f, Height = 0.4f,
                RadialSegments = 8,
            },
            Position = new Vector3(0, 1.45f, 0.42f),
            RotationDegrees = new Vector3(90, 0, 0),
            MaterialOverride = new StandardMaterial3D
            {
                AlbedoColor = new Color(0.95f, 0.8f, 0.3f), Roughness = 0.8f,
            },
        };
        _pawn.AddChild(nose);
        AddChild(_pawn);
        _pathLine = new MeshInstance3D
        {
            Mesh = new ImmediateMesh(),
            CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
            MaterialOverride = new StandardMaterial3D
            {
                AlbedoColor = new Color(0.35f, 0.8f, 1f),
                ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded,
            },
        };
        AddChild(_pathLine);
    }

    // Segment panel lives on its own layer: visible even in minimal-UI
    // captures, where the builder dock is hidden.
    private void BuildSegmentUi()
    {
        var layer = new CanvasLayer();
        AddChild(layer);
        var panel = new PanelContainer { Position = new Vector2(10, 56) };
        panel.AddThemeStyleboxOverride("panel", Box(PanelCol));
        layer.AddChild(panel);
        var vbox = new VBoxContainer();
        vbox.AddThemeConstantOverride("separation", 4);
        panel.AddChild(vbox);
        _segmentLabel = MakeLabel("", 15);
        vbox.AddChild(_segmentLabel);
        _stationLabel = MakeLabel("", 12);
        vbox.AddChild(_stationLabel);
        var row = new HBoxContainer();
        row.AddThemeConstantOverride("separation", 6);
        row.AddChild(MakeBtn("Advance segment", () => AdvanceSegment()));
        var autoBtn = MakeBtn("Auto-maintain", () =>
        {
            _autoMaintain = !_autoMaintain;
            RefreshSegmentUi();
        }, "8 s idle: pawn seeks the current segment's station");
        autoBtn.ToggleMode = true;
        autoBtn.ButtonPressed = true;
        row.AddChild(autoBtn);
        vbox.AddChild(row);
        RefreshSegmentUi();
    }

    private void RefreshSegmentUi()
    {
        UpdateFlameVisibility();
        if (_segmentLabel is null) return;
        var stations = Stations.Derive(_world);
        string tag = Stations.PawnTagForSegment(_segment, stations);
        _segmentLabel.Text =
            $"{Stations.SegmentLabel(_segment)} · pawn: {tag}" +
            (_autoMaintain ? "" : " · auto off");
        var (_, missing, maintainable) = Stations.Completeness(stations);
        string home = maintainable
            ? "Home: maintainable (sleep/cook/eat/storage)"
            : $"Home: missing {string.Join(", ", missing)}";
        string pawn = _pawnStation is { } s
            ? _pawnPath.Count > 0
                ? $"Pawn: walking to {s.Tag} ({s.DecorType})"
                : $"Pawn: at {s.Tag} ({s.DecorType})"
            : stations.Any(s => s.Tag == tag && s.IsOpen(_segment))
                ? $"Pawn: can't get to {tag}, the way is blocked"
                : $"Pawn: no open {tag} station";
        _stationLabel.Text = $"{home}\n{pawn}"
            + (_cutOff.Count > 0 ? $"\nNo way to: {string.Join(", ", _cutOff)}" : "");
    }

    private void AdvanceSegment()
    {
        _segment = Stations.Mod(_segment + 1);
        _idleSeconds = 0;
        SeekSegmentStation(auto: false);
    }

    /// <summary>Send the pawn to the open station for this segment that is the
    /// shortest walk away, and note which stations it can't reach at all.</summary>
    private void SeekSegmentStation(bool auto)
    {
        var stations = Stations.Derive(_world);
        string tag = Stations.PawnTagForSegment(_segment, stations);
        var at = new Vec3(_pawn.Position.X, _pawnFloor, _pawn.Position.Z);
        if (_nav is null)
        {
            var shut = _sim?.ShutDoors().ToList() ?? new();
            _nav = new NavGrid(_world, new[] { at }, shut.Select(d => (d.min, d.max)),
                _world.Terrain.IsLevel ? null : _world.Terrain.HeightAt);
            _navShut = shut.Select(d => d.id).ToHashSet();
        }
        int start = _nav.Nearest(at, 1);
        if (start < 0) // built over, or left behind by another building: step aside
        {
            start = _nav.Nearest(at);
            var free = V(_nav.PointOf(start));
            (_pawn.Position, _pawnFloor) = (free, free.Y);
        }
        var ways = _nav.WaysFrom(start);
        _pawnStation = null;
        _pawnAutoSeek = auto;
        _pawnPath.Clear();
        _cutOff.Clear();
        int goal = -1;
        foreach (var s in stations)
        {
            int spot = _nav.SpotFor(s, ways);
            if (spot < 0) _cutOff.Add(BuilderCatalog.Decor[s.DecorType].Name);
            else if (s.Tag == tag && s.IsOpen(_segment)
                     && (goal < 0 || ways.Distance[spot] < ways.Distance[goal]))
                (goal, _pawnStation) = (spot, s);
        }
        if (goal >= 0)
            foreach (var p in _nav.PathTo(goal, ways).Skip(goal == start ? 0 : 1)) _pawnPath.Add(V(p));
        DrawPath();
        RefreshSegmentUi();
    }

    private void DrawPath()
    {
        var line = (ImmediateMesh)_pathLine.Mesh;
        line.ClearSurfaces();
        // A flat ribbon a little above the floor; a one-pixel line vanishes when zoomed out.
        var ribbon = new List<Vector3>();
        var a = new Vector3(_pawn.Position.X, _pawnFloor, _pawn.Position.Z);
        foreach (var b in _pawnPath)
        {
            var side = (b - a).Cross(Vector3.Up);
            if (side.LengthSquared() < 1e-6f) continue;
            side = side.Normalized() * 0.04f;
            ribbon.AddRange(new[] { a - side, b - side, b + side, a - side, b + side, a + side });
            a = b;
        }
        if (ribbon.Count == 0) return; // an empty surface is an error
        line.SurfaceBegin(Mesh.PrimitiveType.Triangles);
        foreach (var v in ribbon) line.SurfaceAddVertex(v + Vector3.Up * 0.04f);
        line.SurfaceEnd();
    }

    private void NoteInput()
    {
        _idleSeconds = 0;
        if (_pawnAutoSeek && _pawnPath.Count > 0)
        {
            // Input cancels an auto-maintain seek before it commits further.
            _pawnPath.Clear();
            _pawnStation = null;
            _pawnAutoSeek = false;
            DrawPath();
            RefreshSegmentUi();
        }
    }

    private void ProcessPawn(double delta)
    {
        _idleSeconds += delta;
        _sinceEdit += delta;
        if (_nav is not null && _sim is not null && !_navShut.SetEquals(_sim.ShutDoors().Select(d => d.id)))
            (_nav, _sinceEdit) = (null, 0); // a door opened or shut
        if (_nav is null && _sinceEdit > 0.3) SeekSegmentStation(_pawnAutoSeek); // after a burst of edits
        else if (_autoMaintain && _idleSeconds >= 8 && _pawnPath.Count == 0 && _pawnStation is null)
        {
            _idleSeconds = 0;
            SeekSegmentStation(auto: true);
        }

        if (_pawnPath.Count == 0)
        {
            // Idle bob at the station.
            _pawnBob += delta;
            _pawn.Position = new Vector3(_pawn.Position.X,
                _pawnFloor + Mathf.Sin((float)_pawnBob * 2.4f) * 0.03f, _pawn.Position.Z);
            return;
        }
        float step = 2.2f * (float)delta;
        var at = new Vector3(_pawn.Position.X, _pawnFloor, _pawn.Position.Z);
        while (step > 0 && _pawnPath.Count > 0)
        {
            var to = _pawnPath[0] - at;
            float dist = to.Length();
            if (new Vector2(to.X, to.Z).LengthSquared() > 1e-6f)
                _pawn.Rotation = new Vector3(0, Mathf.Atan2(to.X, to.Z), 0);
            if (dist > step) { at += to / dist * step; break; }
            at = _pawnPath[0];
            step -= dist;
            _pawnPath.RemoveAt(0);
        }
        (_pawn.Position, _pawnFloor) = (at, at.Y);
        DrawPath();
        if (_pawnPath.Count > 0) return;
        _pawnAutoSeek = false;
        FaceStation();
        RefreshSegmentUi();
    }

    private void FaceStation()
    {
        if (_pawnStation is not { } s) return;
        Vector3 to = new((float)s.Pos.X - _pawn.Position.X, 0,
                         (float)s.Pos.Z - _pawn.Position.Z);
        if (to.LengthSquared() > 0.0001f)
            _pawn.Rotation = new Vector3(0, Mathf.Atan2(to.X, to.Z), 0);
    }
}
