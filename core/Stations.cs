// Furniture stations: decor that NPCs / idle auto-maintain use on the
// Dawnwalker segment clock (16 segments: day 0-7, night 8-15). Pure data:
// a station is a tag + open segments + approach point derived from placed
// decor, so a future doctor/blacksmith station is one new decor def row,
// no new code. Exported in the save/building file; readers use the tag,
// never the decor id.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public sealed record Station(string Tag, string DecorType, int DecorId,
    Vec3 Pos, double Yaw, Vec3 Approach, IReadOnlyList<int> OpenSegments)
{
    public bool IsOpen(int segment) => OpenSegments.Contains(segment);
}

public static class Stations
{
    public const int SegmentsPerDay = 16; // 8 day + 8 night

    /// <summary>Tags a maintainable home needs (completeness readout).</summary>
    public static readonly string[] HomeTags = { "sleep", "cook", "eat", "storage" };

    /// <summary>Demo pawn segment table: segment -> station tag it seeks.
    /// Day: cook, eat, storage x4, cook, eat. Night: sleep.</summary>
    public static string PawnTagForSegment(int segment) => Mod(segment) switch
    {
        0 => "cook",
        1 => "eat",
        6 => "cook",
        7 => "eat",
        >= 8 => "sleep",
        _ => "storage",
    };

    /// <summary>The same table for a building's stations: mid-day the pawn works
    /// the forge (segment 3) and the doctor's cot (4) when there is one.</summary>
    public static string PawnTagForSegment(int segment, IEnumerable<Station> stations)
    {
        string? work = Mod(segment) switch { 3 => "blacksmith", 4 => "doctor", _ => null };
        return work is not null && stations.Any(s => s.Tag == work && s.IsOpen(Mod(segment)))
            ? work : PawnTagForSegment(segment);
    }

    public static int Mod(int segment) =>
        ((segment % SegmentsPerDay) + SegmentsPerDay) % SegmentsPerDay;

    public static string SegmentLabel(int segment)
    {
        int s = Mod(segment);
        return s < 8 ? $"Day {s + 1}/8" : $"Night {s - 7}/8";
    }

    /// <summary>Stand-here point in front of the furniture. Facing is
    /// (sin yaw, 0, cos yaw): yaw 0 faces +z, yaw pi/2 faces +x.</summary>
    public static Vec3 ApproachPoint(Vec3 pos, double yaw, double offset) =>
        new(pos.X + Math.Sin(yaw) * offset, pos.Y, pos.Z + Math.Cos(yaw) * offset);

    /// <summary>Stations derived from placed decor whose def carries a tag.</summary>
    public static List<Station> Derive(BuildWorld world)
    {
        var stations = new List<Station>();
        foreach (var n in world.Decor)
        {
            if (n is not JsonObject d) continue;
            string? type = d["type"]?.GetValue<string>();
            if (type is null || !BuilderCatalog.Decor.TryGetValue(type, out var def)
                || def.Station is null) continue;
            var p = d["pos"] as JsonObject;
            var pos = new Vec3(
                p?["x"]?.GetValue<double>() ?? 0,
                p?["y"]?.GetValue<double>() ?? 0,
                p?["z"]?.GetValue<double>() ?? 0);
            double yaw = d["yaw"]?.GetValue<double>() ?? 0;
            double offset = def.Approach > 0
                ? def.Approach
                : def.FpD * Catalog.Cell / 2 + 0.5;
            stations.Add(new Station(def.Station, type,
                d["id"]?.GetValue<int>() ?? 0, pos, yaw,
                ApproachPoint(pos, yaw, offset),
                def.OpenSegments ?? Array.Empty<int>()));
        }
        return stations;
    }

    /// <summary>Nearest open station of a tag to a point, or null.</summary>
    public static Station? NearestOpen(IEnumerable<Station> stations,
        string tag, int segment, Vec3 from)
    {
        Station? best = null;
        double bestD = double.MaxValue;
        foreach (var s in stations)
        {
            if (s.Tag != tag || !s.IsOpen(segment)) continue;
            var d = s.Approach - from;
            double dist = d.X * d.X + d.Z * d.Z;
            if (dist < bestD) { bestD = dist; best = s; }
        }
        return best;
    }

    /// <summary>House completeness: which home tags are present/missing.</summary>
    public static (List<string> present, List<string> missing, bool maintainable)
        Completeness(IEnumerable<Station> stations)
    {
        var tags = new HashSet<string>(stations.Select(s => s.Tag));
        var present = HomeTags.Where(tags.Contains).ToList();
        var missing = HomeTags.Where(t => !tags.Contains(t)).ToList();
        return (present, missing, missing.Count == 0);
    }

    public static JsonArray ToJson(IEnumerable<Station> stations)
    {
        var arr = new JsonArray();
        foreach (var s in stations)
            arr.Add(new JsonObject
            {
                ["tag"] = s.Tag,
                ["decor"] = s.DecorType,
                ["decorId"] = s.DecorId,
                ["pos"] = new JsonObject
                    { ["x"] = s.Pos.X, ["y"] = s.Pos.Y, ["z"] = s.Pos.Z },
                ["yaw"] = s.Yaw,
                ["approach"] = new JsonObject
                {
                    ["x"] = s.Approach.X, ["y"] = s.Approach.Y, ["z"] = s.Approach.Z,
                },
                ["open"] = new JsonArray(s.OpenSegments
                    .Select(i => (JsonNode)JsonValue.Create(i)).ToArray()),
            });
        return arr;
    }
}
