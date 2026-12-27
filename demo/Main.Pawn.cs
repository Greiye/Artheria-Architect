// Building pawn + Dawnwalker segment clock demo: the pawn lives in the
// building using furniture stations (core/Stations.cs). Segment table:
// cook/eat/storage/cook/eat by day, sleep at night. Idle auto-maintain:
// 8 s without input (toggle, default on) and the pawn seeks the current
// segment's station; any input cancels an auto-seek. Movement is
// straight-line to the approach point — no pathfinding in this demo.
using System;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private Node3D _pawn = null!;
    private Label _segmentLabel = null!;
    private Label _stationLabel = null!;
    private int _segment;               // 0-7 day, 8-15 night
    private Vector3? _pawnTarget;
    private Station? _pawnStation;
    private bool _pawnAutoSeek;
    private bool _autoMaintain = true;
    private double _idleSeconds;
    private double _pawnBob;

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
        string tag = Stations.PawnTagForSegment(_segment);
        _segmentLabel.Text =
            $"{Stations.SegmentLabel(_segment)} · pawn: {tag}" +
            (_autoMaintain ? "" : " · auto off");
        var stations = Stations.Derive(_world);
        var (_, missing, maintainable) = Stations.Completeness(stations);
        string home = maintainable
            ? "Home: maintainable (sleep/cook/eat/storage)"
            : $"Home: missing {string.Join(", ", missing)}";
        string pawn = _pawnStation is { } s
            ? _pawnTarget is not null
                ? $"Pawn: walking to {s.Tag} ({s.DecorType})"
                : $"Pawn: at {s.Tag} ({s.DecorType})"
            : $"Pawn: no open {tag} station";
        _stationLabel.Text = $"{home}\n{pawn}";
    }

    private void AdvanceSegment()
    {
        _segment = Stations.Mod(_segment + 1);
        _idleSeconds = 0;
        SeekSegmentStation(auto: false);
    }

    /// <summary>Send the pawn to the nearest open station for this segment.</summary>
    private void SeekSegmentStation(bool auto)
    {
        string tag = Stations.PawnTagForSegment(_segment);
        var from = new Vec3(_pawn.Position.X, _pawn.Position.Y, _pawn.Position.Z);
        _pawnStation = Stations.NearestOpen(Stations.Derive(_world), tag, _segment, from);
        _pawnAutoSeek = auto;
        _pawnTarget = _pawnStation is { } s
            ? new Vector3((float)s.Approach.X, (float)s.Approach.Y, (float)s.Approach.Z)
            : null;
        RefreshSegmentUi();
    }

    private void NoteInput()
    {
        _idleSeconds = 0;
        if (_pawnAutoSeek && _pawnTarget is not null)
        {
            // Input cancels an auto-maintain seek before it commits further.
            _pawnTarget = null;
            _pawnAutoSeek = false;
            RefreshSegmentUi();
        }
    }

    private void ProcessPawn(double delta)
    {
        _idleSeconds += delta;
        if (_autoMaintain && _idleSeconds >= 8 && _pawnTarget is null
            && (_pawnStation is null
                || _pawnStation.Tag != Stations.PawnTagForSegment(_segment)))
            SeekSegmentStation(auto: true);

        if (_pawnTarget is { } target)
        {
            Vector3 flat = new(target.X, _pawn.Position.Y, target.Z);
            Vector3 to = flat - _pawn.Position;
            float dist = to.Length();
            float step = 2.2f * (float)delta;
            if (dist <= step)
            {
                _pawn.Position = new Vector3(target.X, target.Y, target.Z);
                _pawnTarget = null;
                _pawnAutoSeek = false;
                FaceStation();
                RefreshSegmentUi();
            }
            else
            {
                _pawn.Position += to.Normalized() * step;
                _pawn.Rotation = new Vector3(0, Mathf.Atan2(to.X, to.Z), 0);
            }
        }
        else
        {
            // Idle bob at the station.
            _pawnBob += delta;
            float baseY = _pawnStation is { } s ? (float)s.Approach.Y : _pawn.Position.Y;
            _pawn.Position = new Vector3(_pawn.Position.X,
                baseY + Mathf.Sin((float)_pawnBob * 2.4f) * 0.03f, _pawn.Position.Z);
        }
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
