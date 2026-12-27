// Catalog data ported from the JS core (core/catalog.js at repo root, hiatus).
// Pure C#: no Godot types anywhere in core/, so the test project can compile
// these files headless and Delver can vendor them later.
using System.Collections.Generic;

namespace ArtheriaCreate.Core;

public sealed record MaterialDef(string Name, double MaxSupport, double MinSupport,
    double VLoss, double HLoss, int Hp, int Price, string Color, string Look);

public sealed record PieceDef(string Name, string Kind, double Cost,
    double Sx, double Sy, double Sz, double Pitch = 0, bool Passable = false,
    string[]? Tags = null, double GripRadius = 0, string Shape = "box");

public static class Catalog
{
    public const double Cell = 0.5;          // metres per cell, as JS CELL
    public const double DefaultThin = 0.15;  // edge-wall thickness, metres

    // Insertion order matters: serialize() writes mats in this order, matching
    // Object.keys(MATERIALS) in the JS core.
    public static readonly IReadOnlyList<string> MaterialOrder = new[]
        { "wood", "core", "stone", "brick", "plaster", "thatch", "marble", "iron" };

    public static readonly IReadOnlyDictionary<string, MaterialDef> Materials =
        new Dictionary<string, MaterialDef>
    {
        ["wood"]    = new("Wood",       100,  10,  0.03125, 0.05,  100, 4,  "#a87a46", "planks"),
        ["core"]    = new("Core wood",  140,  10,  0.025,   0.04,  180, 7,  "#6f4a2c", "planks"),
        ["stone"]   = new("Stone",      1000, 100, 0.03125, 0.25,  300, 6,  "#9a9c95", "blocks"),
        ["brick"]   = new("Clay brick", 600,  60,  0.03,    0.2,   220, 5,  "#a85a3f", "brick"),
        ["plaster"] = new("Plaster",    300,  30,  0.04,    0.2,   120, 3,  "#e4dccb", "plain"),
        ["thatch"]  = new("Thatch",     60,   6,   0.05,    0.07,  60,  2,  "#c9a75a", "straw"),
        ["marble"]  = new("Marble",     1200, 120, 0.03,    0.3,   400, 12, "#e8eaec", "marble"),
        ["iron"]    = new("Iron",       1500, 20,  0.0175,  0.0175, 500, 15, "#5d636b", "metal"),
    };

    private const double T = 0.2; // piece board thickness
    private static double Hyp(double a, double b) => System.Math.Sqrt(a * a + b * b);
    private static PieceDef Slope(string name, string kind, double run, double rise, double cost) =>
        new(name, kind, cost, 2, T, Hyp(run, rise), Pitch: -System.Math.Atan2(rise, run));
    // Roof 30: 2 m footprint run kept, pitch exactly -30 deg (15 deg grid).
    private static PieceDef Gable(string name, double span, double pitchDeg, double thick) =>
        new(name, "gable", 2, span, span / 2 * System.Math.Tan(pitchDeg * System.Math.PI / 180), thick,
            Tags: new[] { "gable" }, Shape: "gable");

    private static PieceDef Roof30() => new("Roof 30", "roof", 2, 2, T,
        2 / System.Math.Cos(System.Math.PI / 6), Pitch: -System.Math.PI / 6);

    /// <summary>Save-file piece id aliases (renamed defs load as their successor).</summary>
    public static string ResolvePieceId(string defId) => defId == "roof26" ? "roof30" : defId;

    // Sizes/anchors from core/catalog.js PIECES (incl. parkour pieces).
    // Snaps/anchors are builder-UI data (slice 2); slice 1 needs size + pitch.
    public static readonly IReadOnlyDictionary<string, PieceDef> Pieces =
        new Dictionary<string, PieceDef>
    {
        ["floor"]       = new("Floor 2x2",    "floor", 2, 2, T, 2),
        ["floorS"]      = new("Floor 1x1",    "floor", 1, 1, T, 1),
        ["wall"]        = new("Wall 2x2",     "wall",  2, 2, 2, T),
        ["halfWall"]    = new("Half wall",    "wall",  1, 2, 1, T),
        ["beam"]        = new("Beam 2m",      "beam",  1, 2, T, T),
        ["pole"]        = new("Pole 2m",      "pole",  1, T, 2, T),
        ["poleS"]       = new("Pole 1m",      "pole",  1, T, 1, T),
        ["roof30"]      = Roof30(),
        ["roof45"]      = Slope("Roof 45", "roof",   2, 2, 2),
        ["stairs"]      = Slope("Stairs",  "stairs", 2, 2, 2),
        ["balanceBeam"] = new("Balance beam 4m", "beam", 2, 4, T, T),
        ["bar"]         = new("Swing bar 2m",    "beam", 1, 2, 0.08, 0.08),
        ["pipe"]        = new("Pipe 4m",         "beam", 2, 4, 0.12, 0.12, Tags: new[] { "climbable" }),
        ["climbPole"]   = new("Climbing pole 3m", "pole", 1, 0.08, 3, 0.08, Tags: new[] { "climbable" }, GripRadius: 0.04),
        ["handhold"]    = new("Handhold 2m",     "ledge", 1, 2, 0.2, 0.3),
        ["log"]         = new("Log 2m",          "log", 3, 2, 0.8, 0.8),
        ["roundTower"]  = new("Round tower 4m",  "tower", 60, 4, 3, 4),
        // Gable walls complementing roof30/roof45: triangular prism, local
        // Sx = span across the roof, Sy = rise = (span/2)*tan(pitch),
        // Sz = thickness. Yaw 90 deg puts the span across a ridge along x.
        ["gable30"]      = Gable("Gable 30", 4, 30, 0.15),
        ["gable30Block"] = Gable("Gable 30 block", 4, 30, 0.5),
        ["gable30Wide"]  = Gable("Gable 30 wide", 8, 30, 0.15),
        ["gable30Half"]  = Gable("Gable 30 half", 2, 30, 0.15),
        ["gable45"]      = Gable("Gable 45", 4, 45, 0.15),
        ["gable45Block"] = Gable("Gable 45 block", 4, 45, 0.5),
        ["gable45Wide"]  = Gable("Gable 45 wide", 8, 45, 0.15),
        ["gable45Half"]  = Gable("Gable 45 half", 2, 45, 0.15),
        // Roof completion kit. Ridge: triangular cap, Sx along ridge.
        // Hip: corner cap, apex over the inner corner. Valley: V-channel.
        // Eave: pitched trim strip along the eave edge.
        ["ridge30"]  = new("Ridge 30", "roof", 1, 2, System.Math.Tan(System.Math.PI / 6), 2,
                           Shape: "ridge", Tags: new[] { "roofkit" }),
        ["ridge45"]  = new("Ridge 45", "roof", 1, 2, 1, 2,
                           Shape: "ridge", Tags: new[] { "roofkit" }),
        ["hip30"]    = new("Hip 30", "roof", 2, 2, 2 * System.Math.Tan(System.Math.PI / 6), 2,
                           Shape: "hip", Tags: new[] { "roofkit" }),
        ["hip45"]    = new("Hip 45", "roof", 2, 2, 2, 2,
                           Shape: "hip", Tags: new[] { "roofkit" }),
        ["valley30"] = new("Valley 30", "roof", 2, 2, System.Math.Tan(System.Math.PI / 6) + 0.2, 2,
                           Shape: "valley", Tags: new[] { "roofkit" }),
        ["valley45"] = new("Valley 45", "roof", 2, 2, 1.2, 2,
                           Shape: "valley", Tags: new[] { "roofkit" }),
        ["eave30"]   = new("Eave trim 30", "roof", 1, 2, 0.08, 0.5,
                           Pitch: -System.Math.PI / 6, Tags: new[] { "roofkit" }),
        ["eave45"]   = new("Eave trim 45", "roof", 1, 2, 0.08, 0.5,
                           Pitch: -System.Math.PI / 4, Tags: new[] { "roofkit" }),
        // Openings kit: frame pieces filling carved 1 m holes.
        ["doorFrame"]   = new("Door + frame", "opening", 2, 1, 2, 0.15,
                              Shape: "door", Tags: new[] { "opening" }),
        ["windowFrame"] = new("Window frame", "opening", 1, 1, 1, 0.15,
                              Shape: "window", Tags: new[] { "opening" }),
        ["zipLine"]     = new("Zip line 8m",     "cable", 2, 0.04, 0.04, Hyp(8, 2),
                              Pitch: -System.Math.Atan2(2, 8), Passable: true),
    };
}
