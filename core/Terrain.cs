// Editable heightfield: heights + a ground layer per vertex on a 0.5 m
// lattice, same save fields as the JS core/Terrain.js. Pure data and brushes;
// BuildWorld uses HeightAt for grounding and records the diffs for undo.
//
// One difference from the JS brushes: the outermost vertices never move, so
// the edited area always meets the flat ground around it without a gap.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public enum BrushOp { Raise, Lower, Flatten, Smooth, Paint }

public readonly record struct GroundLayer(string Id, string Name, string Color);

/// <summary>One changed vertex: height and layer before and after.</summary>
public readonly record struct VertexEdit(float H0, byte L0, float H1, byte L1);

public sealed class Terrain
{
    public static readonly GroundLayer[] Layers =
    {
        new("grass", "Grass", "#5c8042"), // matches the flat ground around it
        new("dirt", "Dirt", "#7a5a3b"),
        new("sand", "Sand", "#c8b27a"),
        new("stone", "Rock", "#7d7f78"),
        new("path", "Path", "#9a8466"),
        new("moss", "Moss", "#3f5e34"),
    };

    public const float MinHeight = -20, MaxHeight = 40;
    private static long _versions;

    public double Size { get; }
    public double Res { get; }
    /// <summary>Vertices per side.</summary>
    public int N { get; }
    public double Ox { get; }
    public double Oz { get; }
    public float[] H { get; }
    public byte[] Layer { get; }
    /// <summary>Unique across all terrains, so a renderer can compare it alone.</summary>
    public long Version { get; private set; } = ++_versions;

    private long _flatVersion = -1;
    private bool _level, _untouched;

    public Terrain(double size = 80, double res = 0.5, double? ox = null, double? oz = null)
    {
        Size = size; Res = res;
        N = (int)Math.Round(size / res) + 1;
        Ox = ox ?? -size / 2; Oz = oz ?? -size / 2;
        H = new float[N * N];
        Layer = new byte[N * N];
    }

    /// <summary>No height anywhere: lookups can skip the lattice.</summary>
    public bool IsLevel { get { Scan(); return _level; } }
    /// <summary>Level and unpainted: nothing worth saving.</summary>
    public bool IsUntouched { get { Scan(); return _untouched; } }

    private void Scan()
    {
        if (_flatVersion == Version) return;
        _flatVersion = Version;
        _level = Array.TrueForAll(H, h => h == 0);
        _untouched = _level && Array.TrueForAll(Layer, l => l == 0);
    }

    public int Index(int i, int j) => j * N + i;

    /// <summary>Bilinear height; 0 outside the edited area.</summary>
    public double HeightAt(double x, double z)
    {
        if (IsLevel) return 0;
        double fx = (x - Ox) / Res, fz = (z - Oz) / Res;
        if (!(fx >= 0 && fz >= 0 && fx <= N - 1 && fz <= N - 1)) return 0;
        int i = Math.Min(N - 2, (int)fx), j = Math.Min(N - 2, (int)fz);
        double u = fx - i, v = fz - j;
        double a = H[j * N + i], b = H[j * N + i + 1];
        double c = H[(j + 1) * N + i], d = H[(j + 1) * N + i + 1];
        return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v;
    }

    /// <summary>Highest ground under a box footprint: corners and centre.</summary>
    public double HighestUnder(Vec3 min, Vec3 max)
    {
        if (IsLevel) return 0;
        double h = HeightAt((min.X + max.X) / 2, (min.Z + max.Z) / 2);
        h = Math.Max(h, Math.Max(HeightAt(min.X, min.Z), HeightAt(max.X, min.Z)));
        return Math.Max(h, Math.Max(HeightAt(min.X, max.Z), HeightAt(max.X, max.Z)));
    }

    /// <summary>Lowest and highest ground over a rectangle in 0.5 m cells.</summary>
    public (double min, double max) RangeOverCells(int x0, int z0, int x1, int z1)
    {
        if (IsLevel) return (0, 0);
        double lo = double.MaxValue, hi = double.MinValue;
        for (int x = x0; x <= x1; x++)
            for (int z = z0; z <= z1; z++)
            {
                double h = HeightAt(x * Catalog.Cell, z * Catalog.Cell);
                lo = Math.Min(lo, h); hi = Math.Max(hi, h);
            }
        return (lo, hi);
    }

    /// <summary>Distance along a ray to the ground, or null.</summary>
    public double? Raycast(Vec3 o, Vec3 d, double maxT)
    {
        if (IsLevel)
        {
            if (d.Y >= -1e-4) return null;
            double t0 = -o.Y / d.Y;
            return t0 > 0 && t0 <= maxT ? t0 : null;
        }
        double Above(double t) => o.Y + d.Y * t - HeightAt(o.X + d.X * t, o.Z + d.Z * t);
        double prev = 0;
        if (Above(0) < 0) return null; // the eye is underground
        for (double t = 0.1; t <= maxT; t += 0.1)
        {
            if (Above(t) <= 0)
            {
                double lo = prev, hi = t;
                for (int i = 0; i < 12; i++)
                {
                    double mid = (lo + hi) / 2;
                    if (Above(mid) <= 0) hi = mid; else lo = mid;
                }
                return hi;
            }
            prev = t;
        }
        return null;
    }

    /// <summary>Apply one dab. Changed vertices are merged into <paramref name="edits"/>,
    /// keeping each vertex's first "before", so a whole stroke is one diff.</summary>
    public bool Brush(BrushOp op, double x, double z, double radius, double strength,
        double target, byte layer, Dictionary<int, VertexEdit> edits)
    {
        int i0 = Math.Max(1, (int)Math.Floor((x - radius - Ox) / Res));
        int i1 = Math.Min(N - 2, (int)Math.Ceiling((x + radius - Ox) / Res));
        int j0 = Math.Max(1, (int)Math.Floor((z - radius - Oz) / Res));
        int j1 = Math.Min(N - 2, (int)Math.Ceiling((z + radius - Oz) / Res));
        var src = op == BrushOp.Smooth ? (float[])H.Clone() : H;
        bool changed = false;
        for (int j = j0; j <= j1; j++)
            for (int i = i0; i <= i1; i++)
            {
                double dx = Ox + i * Res - x, dz = Oz + j * Res - z;
                double dist = Math.Sqrt(dx * dx + dz * dz);
                if (dist > radius) continue;
                double f = 0.5 + 0.5 * Math.Cos(Math.PI * dist / radius);
                int id = Index(i, j);
                double h = H[id];
                byte l = Layer[id];
                switch (op)
                {
                    case BrushOp.Raise: h += strength * f; break;
                    case BrushOp.Lower: h -= strength * f; break;
                    case BrushOp.Flatten:
                        h += (target - h) * Math.Min(1, strength * 2 * f);
                        break;
                    case BrushOp.Smooth:
                    {
                        double sum = 0;
                        for (int dj = -1; dj <= 1; dj++)
                            for (int di = -1; di <= 1; di++)
                                sum += src[Index(i + di, j + dj)];
                        h += (sum / 9 - h) * Math.Min(1, strength * 2 * f);
                        break;
                    }
                    case BrushOp.Paint: if (f > 0.3) l = layer; break;
                }
                changed |= Edit(id, (float)Math.Clamp(h, MinHeight, MaxHeight), l, edits);
            }
        return changed;
    }

    /// <summary>Set one vertex and record it.</summary>
    public bool Edit(int id, float h, byte layer, Dictionary<int, VertexEdit> edits)
    {
        float h0 = H[id]; byte l0 = Layer[id];
        if (h == h0 && layer == l0) return false;
        edits[id] = edits.TryGetValue(id, out var e)
            ? e with { H1 = h, L1 = layer }
            : new VertexEdit(h0, l0, h, layer);
        H[id] = h; Layer[id] = layer;
        Version = ++_versions;
        return true;
    }

    public void Apply(Dictionary<int, VertexEdit> edits, bool forward)
    {
        foreach (var (id, e) in edits)
        {
            H[id] = forward ? e.H1 : e.H0;
            Layer[id] = forward ? e.L1 : e.L0;
        }
        Version = ++_versions;
    }

    public JsonObject ToJson() => new()
    {
        ["size"] = Size, ["res"] = Res, ["ox"] = Ox, ["oz"] = Oz,
        ["h"] = new JsonArray(H.Select(h => (JsonNode)JsonValue.Create(Math.Round((double)h, 3))).ToArray()),
        ["layer"] = new JsonArray(Layer.Select(l => (JsonNode)JsonValue.Create((int)l)).ToArray()),
    };

    /// <summary>Null when the field is not a terrain this reader understands.</summary>
    public static Terrain? FromJson(JsonNode? node)
    {
        try
        {
            if (node is not JsonObject o || o["h"] is not JsonArray h || o["layer"] is not JsonArray l)
                return null;
            double size = o["size"]!.GetValue<double>(), res = o["res"]!.GetValue<double>();
            if (!(res > 0 && size / res >= 2 && size / res <= 2048)) return null;
            var t = new Terrain(size, res, o["ox"]!.GetValue<double>(), o["oz"]!.GetValue<double>());
            if (h.Count != t.H.Length || l.Count != t.H.Length) return null;
            for (int i = 0; i < t.H.Length; i++)
            {
                t.H[i] = (float)h[i]!.GetValue<double>();
                t.Layer[i] = (byte)Math.Clamp(l[i]!.GetValue<int>(), 0, Layers.Length - 1);
            }
            t.Version = ++_versions;
            return t;
        }
        catch (Exception e) when (e is InvalidOperationException or FormatException or NullReferenceException)
        {
            return null;
        }
    }
}
