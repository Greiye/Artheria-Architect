// Real size and place of placed decor, from its model. One source for picking,
// collision, flames and walking: a def's local boxes, turned by the decor's yaw.
using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

/// <summary>An axis-aligned box in a decor's own space (+z is its front).</summary>
public readonly record struct LocalBox(Vec3 Min, Vec3 Max);

public static class DecorShape
{
    public static DecorDef? DefOf(JsonNode? decor) =>
        decor is JsonObject d && d["type"]?.GetValue<string>() is { } type
        && BuilderCatalog.Decor.TryGetValue(type, out var def) ? def : null;

    public static Vec3 PosOf(JsonObject decor)
    {
        double V(string k) => decor["pos"]?[k]?.GetValue<double>() ?? 0;
        return new Vec3(V("x"), V("y"), V("z"));
    }

    public static double YawOf(JsonObject decor) => decor["yaw"]?.GetValue<double>() ?? 0;

    /// <summary>Local point to world, for a decor at pos turned by yaw.</summary>
    public static Vec3 ToWorld(Vec3 local, Vec3 pos, double yaw)
    {
        double c = Math.Cos(yaw), s = Math.Sin(yaw);
        return new Vec3(pos.X + c * local.X + s * local.Z, pos.Y + local.Y,
                        pos.Z - s * local.X + c * local.Z);
    }

    /// <summary>The whole model as one box, in metres.</summary>
    public static LocalBox Extent(DecorDef def)
    {
        if (def.Model is { } key && PropModels.All.TryGetValue(key, out var m))
            return new LocalBox(Scale(m.Min, def.Scale), Scale(m.Max, def.Scale));
        double w = def.FpW * Catalog.Cell / 2, d = def.FpD * Catalog.Cell / 2;
        return new LocalBox(new Vec3(-w, 0, -d), new Vec3(w, def.H, d));
    }

    /// <summary>What a body bumps into. Nothing for flat pieces and small pickups.</summary>
    public static IReadOnlyList<LocalBox> SolidBoxes(DecorDef def) =>
        def.Flat || def.Rule == "surface" ? Array.Empty<LocalBox>()
        : def.Solids ?? new[] { Extent(def) };

    /// <summary>World-space bounds of a known decor.</summary>
    public static (Vec3 min, Vec3 max) Bounds(DecorDef def, Vec3 pos, double yaw)
    {
        var e = Extent(def);
        double x0 = double.MaxValue, z0 = double.MaxValue, x1 = double.MinValue, z1 = double.MinValue;
        for (int i = 0; i < 4; i++)
        {
            var p = ToWorld(new Vec3((i & 1) != 0 ? e.Max.X : e.Min.X, 0,
                                     (i & 2) != 0 ? e.Max.Z : e.Min.Z), pos, yaw);
            x0 = Math.Min(x0, p.X); x1 = Math.Max(x1, p.X);
            z0 = Math.Min(z0, p.Z); z1 = Math.Max(z1, p.Z);
        }
        return (new Vec3(x0, pos.Y + e.Min.Y, z0), new Vec3(x1, pos.Y + e.Max.Y, z1));
    }

    private static Vec3 Scale(Vec3 v, double s) => new(v.X * s, v.Y * s, v.Z * s);
}
