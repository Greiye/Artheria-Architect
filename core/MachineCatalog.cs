// Machine parts: levers, gates, timers and the doors they drive. Pure data,
// no Godot types. Placed parts are ordinary decor entries (same save list),
// so ids, undo and export already work; the "logic_"/"mech_" prefixes keep
// them clear of the web version's electrical decor ids.
using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public enum MachineKind
{
    Lever, Button, Plate, NightSensor,       // inputs: a player, a pawn or the clock
    And, Or, Xor, Not,                       // gates: any number of inputs
    Latch, Toggle, Delay, Pulse,             // memory and time
    Door, Portcullis,                        // outputs that move
}

/// <summary>W x H x D in metres; local +z is the front. Wall-mounted parts sit
/// with their back on the wall. Travel = seconds from shut to open.</summary>
public sealed record MachineDef(string Name, MachineKind Kind, double W, double H,
    double D, int Price, string Hint, double Time = 0, double Travel = 0)
{
    public bool HasInput => Kind is not (MachineKind.Lever or MachineKind.Button
        or MachineKind.Plate or MachineKind.NightSensor);
    public bool HasOutput => !Moves;
    public bool Moves => Kind is MachineKind.Door or MachineKind.Portcullis;
    public bool Usable => Kind is MachineKind.Lever or MachineKind.Button;
    /// <summary>Floor-only parts; everything else also mounts on walls.</summary>
    public bool FloorOnly => Moves || Kind == MachineKind.Plate;
    /// <summary>State kept in the save (decor "on").</summary>
    public bool Stored => Kind is MachineKind.Lever or MachineKind.Latch or MachineKind.Toggle;
    public bool Timed => Time > 0;
}

public static class MachineCatalog
{
    public static readonly IReadOnlyDictionary<string, MachineDef> Parts =
        new Dictionary<string, MachineDef>
    {
        ["logic_lever"]  = new("Lever", MachineKind.Lever, 0.3, 0.4, 0.2, 10, "Stays where you put it."),
        ["logic_button"] = new("Button", MachineKind.Button, 0.25, 0.25, 0.1, 10,
            "On for its set time after each press.", Time: 1),
        ["logic_plate"]  = new("Pressure plate", MachineKind.Plate, 0.9, 0.06, 0.9, 15,
            "On while someone stands on it."),
        ["logic_night"]  = new("Night sensor", MachineKind.NightSensor, 0.35, 0.35, 0.12, 25,
            "On at night. Invert it for day."),
        ["logic_and"]    = new("AND gate", MachineKind.And, 0.45, 0.35, 0.12, 15, "On when every input is on."),
        ["logic_or"]     = new("OR gate", MachineKind.Or, 0.45, 0.35, 0.12, 15, "On when any input is on."),
        ["logic_xor"]    = new("XOR gate", MachineKind.Xor, 0.45, 0.35, 0.12, 15,
            "On when an odd number of inputs is on."),
        ["logic_not"]    = new("NOT gate", MachineKind.Not, 0.45, 0.35, 0.12, 15, "On when no input is on."),
        ["logic_latch"]  = new("Latch", MachineKind.Latch, 0.45, 0.35, 0.12, 20,
            "Set turns it on, reset turns it off. Reset wins."),
        ["logic_toggle"] = new("Toggle", MachineKind.Toggle, 0.45, 0.35, 0.12, 20,
            "Flips each time its input turns on."),
        ["logic_delay"]  = new("Delay", MachineKind.Delay, 0.45, 0.35, 0.12, 20,
            "Follows its input once that has held for the set time.", Time: 1),
        ["logic_pulse"]  = new("Pulse", MachineKind.Pulse, 0.45, 0.35, 0.12, 20,
            "On for the set time each time its input turns on.", Time: 1),
        ["mech_door"]    = new("Swing door", MachineKind.Door, 1, 2, 0.1, 40,
            "Open while its input is on. Fits a 1 m gap.", Travel: 0.6),
        ["mech_portcullis"] = new("Portcullis", MachineKind.Portcullis, 2, 3, 0.12, 120,
            "Raised while its input is on. Fits a 2 m gap.", Travel: 1.8),
    };

    /// <summary>Ordinary decor that a link can switch (always lit without one).</summary>
    public static bool IsLight(string? type) => type is "torch" or "lantern";

    public static readonly double[] TimeSteps = { 0.25, 0.5, 1, 2, 5, 10 };

    public static double NextTime(double t)
    {
        foreach (double s in TimeSteps) if (s > t + 1e-6) return s;
        return TimeSteps[0];
    }

    public static MachineDef? DefOf(JsonNode? decor) =>
        TypeOf(decor) is { } t && Parts.TryGetValue(t, out var d) ? d : null;

    public static string? TypeOf(JsonNode? decor) =>
        decor is JsonObject o && o["type"] is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;

    /// <summary>Decor JSON for a part. onWall: pos is the point on the wall
    /// face and the part stands out from it along its yaw.</summary>
    public static JsonObject PartJson(string type, Vec3 pos, double yaw, bool onWall = false)
    {
        var def = Parts[type];
        double sin = Math.Sin(yaw), cos = Math.Cos(yaw);
        if (onWall) pos += new Vec3(sin * def.D / 2, 0, cos * def.D / 2);
        double hx = (Math.Abs(cos) * def.W + Math.Abs(sin) * def.D) / 2;
        double hz = (Math.Abs(sin) * def.W + Math.Abs(cos) * def.D) / 2;
        return new JsonObject
        {
            ["type"] = type,
            ["r"] = 0,
            ["pos"] = new JsonObject { ["x"] = pos.X, ["y"] = pos.Y, ["z"] = pos.Z },
            ["yaw"] = yaw,
            ["occ"] = new JsonArray(),
            ["host"] = new JsonObject { ["cells"] = new JsonArray() },
            ["bounds"] = new JsonObject
            {
                ["minx"] = pos.X - hx, ["maxx"] = pos.X + hx,
                ["minz"] = pos.Z - hz, ["maxz"] = pos.Z + hz,
                ["top"] = pos.Y + def.H,
            },
        };
    }
}
