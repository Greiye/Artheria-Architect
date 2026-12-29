// Builder UI: top bar + bottom dock mirroring the online sandbox layout
// (Build/Edit/Furnish tabs, Structure/Blocks/Parkour groups, material
// swatches, height, thickness). Power/Generate tabs are present but
// disabled. Panels are dark + semi-transparent.
using System;
using System.Collections.Generic;
using System.Linq;
using ArtheriaCreate.Core;
using Godot;

namespace ArtheriaCreate.Demo;

public partial class Main
{
    private CanvasLayer? _uiLayer;
    private Label _costLabel = null!;
    private Label _perfLabel = null!;
    private Label _hintLabel = null!;
    private Button _undoBtn = null!;
    private Button _redoBtn = null!;
    private Button _playButton = null!;
    private GridContainer _toolGrid = null!;
    private HBoxContainer _groupRow = null!;
    private PanelContainer _exportPanel = null!;
    private LineEdit _exportName = null!;
    private OptionButton _exportFront = null!;
    private OptionButton _exportDistrict = null!;
    private FileDialog _saveDialog = null!;
    private FileDialog _loadDialog = null!;
    private FileDialog _exportDialog = null!;
    private ExportTarget _exportTarget;

    private string _tab = "Build";
    private string _group = "Structure";
    private readonly List<(Button btn, string id)> _tabBtns = new();
    private readonly List<(Button btn, string id)> _groupBtns = new();
    private readonly List<(Button btn, string id)> _toolBtns = new();
    private readonly List<(Button btn, string id)> _matBtns = new();
    private readonly List<(Button btn, int id)> _heightBtns = new();
    private readonly List<(Button btn, bool id)> _thickBtns = new();

    private static readonly Color PanelCol = new(0.07f, 0.09f, 0.10f, 0.90f);
    private static readonly Color BtnCol = new(0.14f, 0.17f, 0.18f, 0.95f);
    private static readonly Color Accent = new(0.16f, 0.75f, 0.72f);

    private static StyleBoxFlat Box(Color bg, int border = 0) => new()
    {
        BgColor = bg,
        BorderColor = Accent,
        BorderWidthLeft = border, BorderWidthRight = border,
        BorderWidthTop = border, BorderWidthBottom = border,
        CornerRadiusTopLeft = 6, CornerRadiusTopRight = 6,
        CornerRadiusBottomLeft = 6, CornerRadiusBottomRight = 6,
        ContentMarginLeft = 10, ContentMarginRight = 10,
        ContentMarginTop = 6, ContentMarginBottom = 6,
    };

    private Button MakeBtn(string text, Action onPress, string tooltip = "")
    {
        var b = new Button { Text = text, TooltipText = tooltip };
        b.AddThemeStyleboxOverride("normal", Box(BtnCol));
        b.AddThemeStyleboxOverride("hover", Box(new Color(0.20f, 0.24f, 0.25f, 0.95f)));
        b.AddThemeStyleboxOverride("pressed", Box(new Color(0.10f, 0.35f, 0.34f, 0.95f), 1));
        b.AddThemeStyleboxOverride("disabled", Box(new Color(0.10f, 0.11f, 0.12f, 0.7f)));
        b.AddThemeColorOverride("font_color", Colors.White);
        b.AddThemeColorOverride("font_disabled_color", new Color(0.5f, 0.52f, 0.55f));
        b.Pressed += onPress;
        return b;
    }

    private static Label MakeLabel(string text, int size = 14)
    {
        var l = new Label { Text = text };
        l.AddThemeColorOverride("font_color", Colors.White);
        l.AddThemeFontSizeOverride("font_size", size);
        return l;
    }

    private void BuildUi()
    {
        var layer = new CanvasLayer();
        _uiLayer = layer;
        AddChild(layer);

        // ---- top-left: undo/redo/toggles/scenes ----
        var topLeft = new HBoxContainer { Position = new Vector2(10, 10) };
        topLeft.AddThemeConstantOverride("separation", 6);
        layer.AddChild(topLeft);
        _undoBtn = MakeBtn("Undo", DoUndo, "Ctrl+Z");
        _redoBtn = MakeBtn("Redo", DoRedo, "Ctrl+Y");
        topLeft.AddChild(_undoBtn);
        topLeft.AddChild(_redoBtn);
        var wallsBtn = MakeBtn("Walls down", () =>
        {
            _wallsDown = !_wallsDown;
            _renderer.RebuildAll(_world, HideCut());
            RefreshStats();
        }, "Hide roofs and upper walls");
        wallsBtn.ToggleMode = true;
        topLeft.AddChild(wallsBtn);
        var texBtn = MakeBtn("Textures", () =>
        {
            _textures = !_textures;
            _renderer.SetAtlasOn(_textures);
        }, "Delta atlas on/off (flat colour fallback)");
        texBtn.ToggleMode = true;
        texBtn.ButtonPressed = true;
        topLeft.AddChild(texBtn);
        topLeft.AddChild(MakeBtn("New", LoadEmpty));
        topLeft.AddChild(MakeBtn("Seed", LoadSeed, "Key 0"));
        topLeft.AddChild(MakeBtn("Yard", () => LoadBuilding(Fixtures[0]), "Key 1"));
        topLeft.AddChild(MakeBtn("Tavern", () => LoadBuilding(Fixtures[1]), "Key 2"));
        topLeft.AddChild(MakeBtn("Gatehouse", LoadGatehouse, "Key 3: levers, gates and a portcullis"));
        _playButton = MakeBtn("Play", TogglePlayMode,
            "WASD move, Shift sprint, Space jump, E use lever/button or pick up/drop, Esc return to build");
        topLeft.AddChild(_playButton);

        // ---- top-right: cost / save / load / export ----
        var topRight = new HBoxContainer();
        topRight.SetAnchorsPreset(Control.LayoutPreset.TopRight);
        topRight.GrowHorizontal = Control.GrowDirection.Begin;
        topRight.Position = new Vector2(-10, 10);
        topRight.AddThemeConstantOverride("separation", 6);
        layer.AddChild(topRight);
        _costLabel = MakeLabel("Cost 0");
        topRight.AddChild(_costLabel);
        topRight.AddChild(MakeBtn("Save", () => _saveDialog.PopupCentered(new Vector2I(800, 520))));
        topRight.AddChild(MakeBtn("Load", () => _loadDialog.PopupCentered(new Vector2I(800, 520))));
        topRight.AddChild(MakeBtn("Export building", ShowExport));

        _perfLabel = MakeLabel("", 12);
        _perfLabel.SetAnchorsPreset(Control.LayoutPreset.CenterTop);
        _perfLabel.Position = new Vector2(-260, 50);
        _perfLabel.Size = new Vector2(520, 20);
        _perfLabel.HorizontalAlignment = HorizontalAlignment.Center;
        layer.AddChild(_perfLabel);

        // ---- bottom dock ----
        var dock = new PanelContainer();
        dock.SetAnchorsPreset(Control.LayoutPreset.BottomWide);
        dock.OffsetTop = -192;
        dock.AddThemeStyleboxOverride("panel", Box(PanelCol));
        layer.AddChild(dock);
        var margin = new MarginContainer();
        margin.AddThemeConstantOverride("margin_left", 12);
        margin.AddThemeConstantOverride("margin_right", 12);
        margin.AddThemeConstantOverride("margin_top", 8);
        margin.AddThemeConstantOverride("margin_bottom", 8);
        dock.AddChild(margin);
        var dockRow = new HBoxContainer();
        dockRow.AddThemeConstantOverride("separation", 18);
        margin.AddChild(dockRow);

        var left = new VBoxContainer { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
        left.AddThemeConstantOverride("separation", 6);
        dockRow.AddChild(left);

        var tabRow = new HBoxContainer();
        tabRow.AddThemeConstantOverride("separation", 6);
        left.AddChild(tabRow);
        foreach (string tab in new[] { "Build", "Edit", "Furnish", "Machines", "Blueprints", "Terrain", "Power", "Generate" })
        {
            string t = tab;
            var b = MakeBtn(t, () => { _tab = t; RebuildTools(); RefreshButtonStates(); });
            if (t is "Power" or "Generate")
            {
                b.Disabled = true;
                b.TooltipText = "Slice 3";
            }
            _tabBtns.Add((b, t));
            tabRow.AddChild(b);
        }

        _groupRow = new HBoxContainer();
        _groupRow.AddThemeConstantOverride("separation", 6);
        left.AddChild(_groupRow);
        foreach (string group in new[] { "Structure", "Roofs", "Blocks", "Parkour" })
        {
            string g = group;
            var b = MakeBtn(g, () => { _group = g; RebuildTools(); RefreshButtonStates(); });
            _groupBtns.Add((b, g));
            _groupRow.AddChild(b);
        }
        foreach (string group in FurnishGroups)
        {
            string g = group;
            var b = MakeBtn(g, () => { _furnishGroup = g; RebuildTools(); RefreshButtonStates(); });
            _groupBtns.Add((b, g));
            _groupRow.AddChild(b);
        }

        var scroll = new ScrollContainer
        {
            SizeFlagsVertical = Control.SizeFlags.ExpandFill,
            HorizontalScrollMode = ScrollContainer.ScrollMode.Disabled,
        };
        left.AddChild(scroll);
        _toolGrid = new GridContainer { Columns = 7 };
        _toolGrid.AddThemeConstantOverride("h_separation", 6);
        _toolGrid.AddThemeConstantOverride("v_separation", 6);
        scroll.AddChild(_toolGrid);

        // ---- right side: material / height / thickness / hint ----
        var right = new VBoxContainer { CustomMinimumSize = new Vector2(320, 0) };
        right.AddThemeConstantOverride("separation", 6);
        dockRow.AddChild(right);
        right.AddChild(MakeLabel("Material"));
        var swatches = new HBoxContainer();
        swatches.AddThemeConstantOverride("separation", 5);
        right.AddChild(swatches);
        foreach (string mat in Catalog.MaterialOrder)
        {
            string m = mat;
            var b = new Button
            {
                CustomMinimumSize = new Vector2(34, 30),
                TooltipText = Catalog.Materials[m].Name,
            };
            b.Pressed += () => { _mat = m; _ghostSig = ""; RefreshButtonStates(); };
            _matBtns.Add((b, m));
            swatches.AddChild(b);
        }
        var heightRow = _heightRow = new HBoxContainer();
        heightRow.AddThemeConstantOverride("separation", 5);
        heightRow.AddChild(MakeLabel("Height"));
        for (int h = 1; h <= 4; h++)
        {
            int hh = h;
            var b = MakeBtn($"{hh} m", () =>
            {
                _heightM = hh; _ghostSig = ""; RefreshButtonStates();
            });
            _heightBtns.Add((b, hh));
            heightRow.AddChild(b);
        }
        right.AddChild(heightRow);
        var thickRow = _thickRow = new HBoxContainer();
        thickRow.AddThemeConstantOverride("separation", 5);
        thickRow.AddChild(MakeLabel("Thickness"));
        foreach (var (label, thin) in new[] { ("Thin 0.15 m", true), ("Block 0.5 m", false) })
        {
            bool t = thin;
            var b = MakeBtn(label, () =>
            {
                _thin = t; _ghostSig = ""; RefreshButtonStates();
            });
            _thickBtns.Add((b, t));
            thickRow.AddChild(b);
        }
        right.AddChild(thickRow);
        _pitchRow = ChoiceRow(right, "Pitch", new[] { ("30°", 30.0), ("45°", 45.0), ("60°", 60.0) },
            () => _roofPitch, v => _roofPitch = (int)v);
        _sizeRow = ChoiceRow(right, "Brush", new[] { ("1.5 m", 1.5), ("3 m", 3.0), ("5 m", 5.0), ("8 m", 8.0) },
            () => _brushSize, v => _brushSize = v);
        _strengthRow = ChoiceRow(right, "Strength", new[] { ("Gentle", 0.25), ("Medium", 0.5), ("Strong", 1.0) },
            () => _brushStrength, v => _brushStrength = v);
        _hintLabel = MakeLabel("Drag between grid points to draw a wall. R rotates.", 12);
        _hintLabel.AutowrapMode = TextServer.AutowrapMode.WordSmart;
        right.AddChild(_hintLabel);

        BuildExportPanel(layer);
        BuildDialogs(layer);
        RebuildTools();
        RefreshButtonStates();
    }

    private HBoxContainer _heightRow = null!, _thickRow = null!, _pitchRow = null!, _sizeRow = null!, _strengthRow = null!;
    private readonly List<(Button btn, double value, Func<double> current)> _choiceBtns = new();

    private HBoxContainer ChoiceRow(Container parent, string label, (string text, double value)[] choices,
        Func<double> current, Action<double> set)
    {
        var row = new HBoxContainer();
        row.AddThemeConstantOverride("separation", 5);
        row.AddChild(MakeLabel(label));
        foreach (var (text, value) in choices)
        {
            var b = MakeBtn(text, () => { set(value); _ghostSig = ""; RefreshButtonStates(); });
            _choiceBtns.Add((b, value, current));
            row.AddChild(b);
        }
        parent.AddChild(row);
        return row;
    }

    private IEnumerable<(ToolKind kind, string id, string label, string hint)> ToolDefs()
    {
        if (_tab == "Build" && _group == "Roofs")
        {
            yield return (ToolKind.Roof, "gable", "Gable roof", "Click a building, or drag over part of it. Material sets the covering, R turns the ridge. Carve removes a roof.");
            yield return (ToolKind.Roof, "hip", "Hip roof", "Click a building, or drag over part of it. Material sets the covering. Carve removes a roof.");
        }
        else if (_tab == "Blueprints")
        {
            yield return (ToolKind.CopyBlueprint, "copy", "Copy", "Click a building to copy all of it, or drag a rectangle to copy one room.");
            foreach (string name in _blueprints.Keys)
                yield return (ToolKind.Blueprint, name, name, "Click to place it. R turns it 90°.");
        }
        else if (_tab == "Terrain")
        {
            yield return (ToolKind.Terrain, "raise", "Raise", "Hold and drag to raise the ground. Shift lowers.");
            yield return (ToolKind.Terrain, "lower", "Lower", "Hold and drag to lower the ground. Shift raises. Buildings that lose their footing fall.");
            yield return (ToolKind.Terrain, "flatten", "Flatten", "Drag from the height you want to level the ground to it.");
            yield return (ToolKind.Terrain, "smooth", "Smooth", "Hold and drag to soften slopes.");
            yield return (ToolKind.Foundation, "foundation", "Foundation", "Drag a rectangle: blocks fill up from the ground to a level top you can build on.");
            yield return (ToolKind.Cellar, "cellar", "Cellar", "Drag a rectangle: digs a room and lines it with the material. Height sets the depth.");
            for (int i = 0; i < Terrain.Layers.Length; i++)
                yield return (ToolKind.Terrain, $"paint{i}", Terrain.Layers[i].Name, $"Drag to paint {Terrain.Layers[i].Name.ToLowerInvariant()}.");
        }
        if (_tab == "Build" && _group == "Structure")
        {
            yield return (ToolKind.Room, "room", "Room", "Drag a rectangle: perimeter walls + floor.");
            yield return (ToolKind.Wall, "wall", "Wall", "Drag between grid points to draw a wall.");
            yield return (ToolKind.Piece, "floor", "Floor 2x2", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "floorS", "Floor 1x1", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "wall", "Wall 2x2", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "halfWall", "Half wall", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "beam", "Beam 2m", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "pole", "Pole 2m", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "poleS", "Pole 1m", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "roof30", "Roof 30", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "roof45", "Roof 45", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            yield return (ToolKind.Piece, "stairs", "Stairs", "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
            foreach (string id in new[]
                     {
                         "gable30", "gable30Block", "gable30Wide", "gable30Half",
                         "gable45", "gable45Block", "gable45Wide", "gable45Half",
                         "ridge30", "ridge45", "hip30", "hip45",
                         "valley30", "valley45", "eave30", "eave45",
                         "doorFrame", "windowFrame",
                     })
                yield return (ToolKind.Piece, id, Catalog.Pieces[id].Name,
                    "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
        }
        else if (_tab == "Build" && _group == "Blocks")
        {
            foreach (var (id, def) in BuilderCatalog.Stamps.Where(s => s.Value.Group == "blocks"))
                yield return (ToolKind.Stamp, id, def.Name, "Click to stamp blocks. R rotates.");
        }
        else if (_tab == "Build" && _group == "Parkour")
        {
            foreach (var (id, def) in BuilderCatalog.Stamps.Where(s => s.Value.Group == "parkour"))
                yield return (ToolKind.Stamp, id, def.Name, id.StartsWith("module", StringComparison.Ordinal)
                    ? "Square 0.5 m-grid module. Adjacent modules merge faces; static collision supports traversal. R rotates."
                    : "Parkour obstacle stamp with static traversal collision. R rotates.");
            foreach (string id in new[]
                     { "balanceBeam", "bar", "pipe", "climbPole", "handhold", "log", "roundTower", "zipLine" })
                yield return (ToolKind.Piece, id, Catalog.Pieces[id].Name, "Click to place. R yaw15, T/G pitch, V roll, F flip, arrows nudge, mid-click copy.");
        }
        else if (_tab == "Edit")
        {
            yield return (ToolKind.Paint, "paint", "Paint", "Click a block/wall to paint it the material colour.");
            yield return (ToolKind.Replace, "replace", "Replace", "Click to change a node's material.");
            yield return (ToolKind.Carve, "carve", "Carve", "Click to remove. Unsupported structure collapses.");
        }
        else if (_tab == "Furnish")
        {
            foreach (var (id, def) in BuilderCatalog.Decor.Where(d => d.Value.Group == _furnishGroup))
                yield return (ToolKind.Decor, id, def.Name, def.Station is { } tag
                    ? $"Station: {tag}. Click to place. R rotates. Pawn/NPCs use it on the segment clock."
                    : def.Pickupable
                        ? "Small prop: click a table or shelf. In Play, E picks it up. R rotates."
                        : def.Rule switch
                        {
                            "wall" => "Click a wall. It hangs flat and faces the room.",
                            "ceiling" => "Click the floor below. It hangs from the ceiling or roof.",
                            _ => "Click to place furniture. R rotates.",
                        });
        }
        else if (_tab == "Machines")
        {
            yield return (ToolKind.Use, "use", "Use", "Click a lever or button to work it.");
            yield return (ToolKind.Link, "link", "Link",
                "Drag from a part that sends a signal to the part it drives. Repeat to change or remove the link. Torches and lanterns can be linked too.");
            yield return (ToolKind.Adjust, "adjust", "Adjust",
                "Click a gate to invert its output, or a timed part to change its time (Shift+click inverts it).");
            foreach (var (id, def) in MachineCatalog.Parts)
                yield return (ToolKind.Machine, id, def.Name, def.Hint
                    + (def.FloorOnly ? " Click the floor to place. R rotates." : " Click a wall or floor to place."));
        }
    }

    private void RebuildTools()
    {
        foreach (var child in _toolGrid.GetChildren()) child.QueueFree();
        _toolBtns.Clear();
        _groupRow.Visible = _tab is "Build" or "Furnish";
        foreach (var (btn, id) in _groupBtns)
            btn.Visible = FurnishGroups.Contains(id) == (_tab == "Furnish");
        if (_tab == "Blueprints") AddBlueprintButtons();
        foreach (var (kind, id, label, hint) in ToolDefs())
        {
            var k = kind; string i = id, h = hint;
            var b = MakeBtn(label, () =>
            {
                _tool = k; _toolId = i; _ghostSig = "";
                CancelFeature();
                // Plaster is the default material and makes a poor roof.
                if (k == ToolKind.Roof && _mat == "plaster") _mat = "thatch";
                _nudge = new Vec3(0, 0, 0);
                if (i == "climbPole") { _pitchSteps = 0; _rollSteps = 0; } // snap vertical
                _hintLabel.Text = h;
                RefreshButtonStates();
            });
            b.CustomMinimumSize = new Vector2(104, 36);
            _toolBtns.Add((b, $"{kind}:{id}"));
            _toolGrid.AddChild(b);
        }
    }

    private void RefreshButtonStates()
    {
        bool roof = _tool == ToolKind.Roof, brush = _tool == ToolKind.Terrain;
        bool plan = _tool is ToolKind.CopyBlueprint or ToolKind.Blueprint or ToolKind.Foundation;
        _heightRow.Visible = !roof && !brush && !plan;
        _thickRow.Visible = _heightRow.Visible && _tool != ToolKind.Cellar;
        _pitchRow.Visible = roof;
        _sizeRow.Visible = _strengthRow.Visible = brush;
        foreach (var (btn, value, current) in _choiceBtns)
        {
            bool on = value == current();
            btn.AddThemeStyleboxOverride("normal", Box(on ? new Color(0.10f, 0.35f, 0.34f, 0.95f) : BtnCol, on ? 1 : 0));
        }
        void Mark(List<(Button btn, string id)> list, string current)
        {
            foreach (var (btn, id) in list)
                btn.AddThemeStyleboxOverride("normal",
                    Box(id == current ? new Color(0.10f, 0.35f, 0.34f, 0.95f) : BtnCol,
                        id == current ? 1 : 0));
        }
        Mark(_tabBtns, _tab);
        Mark(_groupBtns, _tab == "Furnish" ? _furnishGroup : _group);
        Mark(_toolBtns, $"{_tool}:{_toolId}");
        foreach (var (btn, id) in _matBtns)
        {
            var col = Color.FromHtml(Catalog.Materials[id].Color);
            btn.AddThemeStyleboxOverride("normal", Box(col, id == _mat ? 3 : 0));
            btn.AddThemeStyleboxOverride("hover", Box(col, 1));
        }
        foreach (var (btn, id) in _heightBtns)
            btn.AddThemeStyleboxOverride("normal",
                Box(id == _heightM ? new Color(0.10f, 0.35f, 0.34f, 0.95f) : BtnCol,
                    id == _heightM ? 1 : 0));
        foreach (var (btn, id) in _thickBtns)
            btn.AddThemeStyleboxOverride("normal",
                Box(id == _thin ? new Color(0.10f, 0.35f, 0.34f, 0.95f) : BtnCol,
                    id == _thin ? 1 : 0));
    }

    private void RefreshStats()
    {
        if (_costLabel is null) return;
        SyncFeatures();
        _costLabel.Text = $"{_data.Name}   Cost {BuilderOps.Cost(_world):N0}";
        _perfLabel.Text =
            $"chunks {_renderer.ChunkCount} · tris {_renderer.Triangles:N0} · " +
            $"rebuild {_renderer.LastRebuildMs:F1} ms · cells {_world.Cells.Count:N0} " +
            $"walls {_world.Walls.Count:N0} pieces {_world.Pieces.Count} decor {_world.Decor.Count}";
        RebuildMachines();
        RebuildFlames();
        (_nav, _sinceEdit) = (null, 0); // the ways through may have changed
        _undoBtn.Disabled = !_world.CanUndo;
        _redoBtn.Disabled = !_world.CanRedo;
        RefreshSegmentUi();
    }

    // ---------- save / load / export ----------
    private void BuildDialogs(CanvasLayer layer)
    {
        _saveDialog = new FileDialog
        {
            FileMode = FileDialog.FileModeEnum.SaveFile,
            Access = FileDialog.AccessEnum.Filesystem,
            Filters = new[] { "*.json ; Build-world save" },
            CurrentFile = "building.build-world.json",
        };
        _saveDialog.FileSelected += path =>
        {
            System.IO.File.WriteAllText(path,
                _world.Serialize().ToJsonString(
                    new System.Text.Json.JsonSerializerOptions { WriteIndented = true }));
            _hintLabel.Text = $"Saved {path}";
        };
        layer.AddChild(_saveDialog);

        _loadDialog = new FileDialog
        {
            FileMode = FileDialog.FileModeEnum.OpenFile,
            Access = FileDialog.AccessEnum.Filesystem,
            Filters = new[] { "*.json ; Building file / save" },
        };
        _loadDialog.FileSelected += path =>
        {
            try { LoadBuilding(path); }
            catch (Exception ex) { _hintLabel.Text = $"Load failed: {ex.Message}"; }
        };
        layer.AddChild(_loadDialog);
        BuildImportDialog(layer);

        _exportDialog = new FileDialog
        {
            FileMode = FileDialog.FileModeEnum.SaveFile,
            Access = FileDialog.AccessEnum.Filesystem,
            Filters = new[] { "*.building.json ; Building file" },
        };
        _exportDialog.FileSelected += path =>
        {
            try
            {
                _data.Name = _exportName.Text;
                _data.Front = BuildingExport.Fronts[_exportFront.Selected];
                _data.Districts = _exportDistrict.Selected == 0
                    ? null
                    : new List<string> { BuildingExport.Districts[_exportDistrict.Selected - 1] };
                _data.Vines ??= 1;
                System.IO.File.WriteAllText(path,
                    BuildingExport.ExportJson(_data, _exportTarget));
                _hintLabel.Text = $"Exported for {_exportTarget}: {path}.{ExportNote()}";
                _exportPanel.Visible = false;
            }
            catch (Exception ex) { _hintLabel.Text = $"Export failed: {ex.Message}"; }
        };
        layer.AddChild(_exportDialog);
    }

    private void BuildExportPanel(CanvasLayer layer)
    {
        var center = new CenterContainer();
        center.SetAnchorsPreset(Control.LayoutPreset.FullRect);
        center.Visible = false;
        layer.AddChild(center);
        _exportPanel = new PanelContainer();
        _exportPanel.AddThemeStyleboxOverride("panel", Box(PanelCol, 1));
        center.AddChild(_exportPanel);
        // Show/hide via the wrapper so it centres.
        _exportPanel.SetMeta("wrapper", center);

        var vbox = new VBoxContainer { CustomMinimumSize = new Vector2(360, 0) };
        vbox.AddThemeConstantOverride("separation", 8);
        _exportPanel.AddChild(vbox);
        vbox.AddChild(MakeLabel("Export building", 18));
        vbox.AddChild(MakeLabel("Name"));
        _exportName = new LineEdit { Text = _data.Name };
        vbox.AddChild(_exportName);
        vbox.AddChild(MakeLabel("Front (door side)"));
        _exportFront = new OptionButton();
        foreach (string f in BuildingExport.Fronts) _exportFront.AddItem(f);
        vbox.AddChild(_exportFront);
        vbox.AddChild(MakeLabel("District (Iron Sparrow)"));
        _exportDistrict = new OptionButton();
        _exportDistrict.AddItem("anywhere");
        foreach (string d in BuildingExport.Districts) _exportDistrict.AddItem(d);
        vbox.AddChild(_exportDistrict);
        var row = new HBoxContainer();
        row.AddThemeConstantOverride("separation", 6);
        row.AddChild(MakeBtn("Export: Delver", () => StartExport(ExportTarget.Delver)));
        row.AddChild(MakeBtn("Export: Iron Sparrow", () => StartExport(ExportTarget.IronSparrow)));
        row.AddChild(MakeBtn("Close", () => SetExportVisible(false)));
        vbox.AddChild(row);
    }

    private void SetExportVisible(bool visible)
    {
        if (_exportPanel.GetMeta("wrapper").AsGodotObject() is Control wrapper)
            wrapper.Visible = visible;
    }

    private void ShowExport()
    {
        _exportName.Text = _data.Name;
        int front = Array.IndexOf(BuildingExport.Fronts, _data.Front);
        _exportFront.Selected = Math.Max(0, front);
        SetExportVisible(true);
    }

    private void StartExport(ExportTarget target)
    {
        _exportTarget = target;
        _exportDialog.CurrentFile = BuildingExport.BuildingFileName(
            string.IsNullOrWhiteSpace(_exportName.Text) ? "building" : _exportName.Text);
        _exportDialog.PopupCentered(new Vector2I(800, 520));
    }
}
