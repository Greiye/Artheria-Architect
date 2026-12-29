// Smooth roofs: closed low-poly prisms at 30/45/60 degrees. The record is the
// JS one (core/roof.js): { kind, x0, z0, x1, z1, y, pitch, overhang, color,
// wallColor } in metres, plus an optional "ridge" ("x" or "z"). The JS core
// infers the ridge from the longer side, so a turned square gable would lose
// its direction there; readers that don't know the field do the same as before.
//
// Triangles wind clockwise seen from outside, which is Godot's front side.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public sealed record RoofDef
{
    public static readonly int[] Pitches = { 30, 45, 60 };
    public const double DefaultOverhang = 0.3;
    private const string WallDefault = "#e4dccb", RidgeDefault = "#6f4a2c", ColorDefault = "#b39a5e";

    public bool Hip { get; init; }
    public double X0 { get; init; }
    public double Z0 { get; init; }
    public double X1 { get; init; }
    public double Z1 { get; init; }
    public double Y { get; init; }
    public double Pitch { get; init; } = 45;
    public double Overhang { get; init; } = DefaultOverhang;
    public string Color { get; init; } = ColorDefault;
    public string WallColor { get; init; } = WallDefault;
    /// <summary>Asked-for ridge direction; null follows the longer side.</summary>
    public bool? RidgeAlongX { get; init; }

    public double A => X0 - Overhang;
    public double B => X1 + Overhang;
    public double C => Z0 - Overhang;
    public double D => Z1 + Overhang;
    // A hip needs its ridge on the longer side or the ends would cross.
    public bool AlongX => Hip || RidgeAlongX is null ? B - A >= D - C : RidgeAlongX.Value;
    public double Slope => Math.Tan(Pitch * Math.PI / 180);
    public double Rise => Slope * (AlongX ? D - C : B - A) / 2;

    /// <summary>Roof surface height above a point, or null outside the roof.</summary>
    public double? TopAt(double x, double z)
    {
        if (x < A || x > B || z < C || z > D) return null;
        double dx = Math.Min(x - A, B - x), dz = Math.Min(z - C, D - z);
        return Y + Slope * (Hip ? Math.Min(dx, dz) : AlongX ? dz : dx);
    }

    /// <summary>Slope area, for the price.</summary>
    public double Area => (B - A) * (D - C) / Math.Cos(Pitch * Math.PI / 180);

    /// <summary>Roof colour for a building material (the JS roof palette where it has one).</summary>
    public static string ColorFor(string mat) => mat switch
    {
        "thatch" => "#b39a5e", "brick" => "#9c5a44", "stone" => "#5d6a72", "wood" => "#7a5a3e",
        _ => Catalog.Materials[mat].Color,
    };

    private static int TileFor(string color)
    {
        string? tile = color.ToLowerInvariant() switch
        {
            "#b39a5e" => "thatch", "#9c5a44" => "roof_tile", "#5d6a72" => "stone_dark", "#7a5a3e" => "wood_dark",
            _ => null,
        };
        if (tile is not null) return BuilderCatalog.TileIndex(tile);
        foreach (string mat in Catalog.MaterialOrder)
            if (string.Equals(Catalog.Materials[mat].Color, color, StringComparison.OrdinalIgnoreCase))
                return BuilderCatalog.TileForMaterial(mat);
        return BuilderCatalog.TileForColor(color);
    }

    public static RoofDef? FromJson(JsonNode? n)
    {
        try
        {
            if (n is not JsonObject o) return null;
            double Num(string k, double or) => o[k]?.GetValue<double>() ?? or;
            var r = new RoofDef
            {
                Hip = o["kind"]?.GetValue<string>() == "hip",
                X0 = o["x0"]!.GetValue<double>(), X1 = o["x1"]!.GetValue<double>(),
                Z0 = o["z0"]!.GetValue<double>(), Z1 = o["z1"]!.GetValue<double>(),
                Y = o["y"]!.GetValue<double>(),
                Pitch = Num("pitch", 45), Overhang = Num("overhang", DefaultOverhang),
                Color = o["color"]?.GetValue<string>() ?? ColorDefault,
                WallColor = o["wallColor"]?.GetValue<string>() ?? WallDefault,
                RidgeAlongX = o["ridge"]?.GetValue<string>() switch { "x" => true, "z" => false, _ => null },
            };
            return r.B > r.A && r.D > r.C && r.Pitch > 0 && r.Pitch < 85 ? r : null;
        }
        catch (Exception e) when (e is InvalidOperationException or FormatException or NullReferenceException)
        {
            return null;
        }
    }

    public JsonObject ToJson()
    {
        var o = new JsonObject
        {
            ["kind"] = Hip ? "hip" : "gable",
            ["x0"] = X0, ["z0"] = Z0, ["x1"] = X1, ["z1"] = Z1, ["y"] = Y,
            ["pitch"] = Pitch, ["overhang"] = Overhang, ["color"] = Color, ["wallColor"] = WallColor,
        };
        if (RidgeAlongX is { } x) o["ridge"] = x ? "x" : "z";
        return o;
    }

    // ---------- mesh ----------
    private const int Bands = 6; // shingle bands per slope, every other one darker

    private sealed class Out
    {
        public readonly List<float> V = new(), N = new(), C = new(), U = new();
        public readonly List<int> I = new();

        /// <summary>Convex polygon, turned so it is clockwise seen from the outward side.</summary>
        public void Face(Vec3 outward, string color, double shade, int tile, params Vec3[] pts)
        {
            // The last band of a hip end is a triangle: drop the doubled corner.
            pts = pts.Where((p, i) => (p - pts[(i + 1) % pts.Length]).Length > 1e-9).ToArray();
            if (pts.Length < 3) return;
            Vec3 n = default;
            for (int i = 1; i + 1 < pts.Length; i++) n += Cross(pts[i] - pts[0], pts[i + 1] - pts[0]);
            double len = n.Length;
            if (len < 1e-9) return; // a pyramid's ridge has no length
            double side = n.X * outward.X + n.Y * outward.Y + n.Z * outward.Z;
            if (side > 0) Array.Reverse(pts); // counter-clockwise from outside
            double s = side > 0 ? 1 / len : -1 / len;
            BuilderCatalog.TryParseHex(color, out double r, out double g, out double b);
            int at = V.Count / 3;
            foreach (var p in pts)
            {
                V.Add((float)p.X); V.Add((float)p.Y); V.Add((float)p.Z);
                N.Add((float)(n.X * s)); N.Add((float)(n.Y * s)); N.Add((float)(n.Z * s));
                C.Add((float)(r * shade)); C.Add((float)(g * shade)); C.Add((float)(b * shade));
                U.Add(tile); U.Add((float)BuilderCatalog.TileLum[tile]);
            }
            for (int i = 1; i + 1 < pts.Length; i++) { I.Add(at); I.Add(at + i); I.Add(at + i + 1); }
        }

        private static Vec3 Cross(Vec3 a, Vec3 b) => new(
            a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X);
    }

    private static Vec3 Mix(Vec3 a, Vec3 b, double t) =>
        new(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t);

    public static MeshData Mesh(IEnumerable<RoofDef> roofs)
    {
        var o = new Out();
        foreach (var r in roofs) r.AddTo(o);
        return new MeshData
        {
            Vertices = o.V.ToArray(), Normals = o.N.ToArray(), Colors = o.C.ToArray(),
            Uvs = o.U.ToArray(), Indices = o.I.ToArray(),
        };
    }

    private void AddTo(Out o)
    {
        bool ax = AlongX;
        // Work in (along the ridge, across it) and turn at the end.
        double u0 = ax ? A : C, u1 = ax ? B : D, v0 = ax ? C : A, v1 = ax ? D : B;
        double mid = (v0 + v1) / 2, top = Y + Rise, inset = Hip ? (v1 - v0) / 2 : 0;
        Vec3 P(double u, double y, double v) => ax ? new Vec3(u, y, v) : new Vec3(v, y, u);
        Vec3 r0 = P(u0 + inset, top, mid), r1 = P(u1 - inset, top, mid);
        int tile = TileFor(Color);

        void SlopeFace(Vec3 outward, Vec3 e0, Vec3 e1, Vec3 t1, Vec3 t0)
        {
            for (int i = 0; i < Bands; i++)
            {
                double a = i / (double)Bands, b = (i + 1) / (double)Bands;
                o.Face(outward, Color, i % 2 == 0 ? 1 : 0.85, tile,
                    Mix(e0, t0, a), Mix(e1, t1, a), Mix(e1, t1, b), Mix(e0, t0, b));
            }
        }

        SlopeFace(P(0, 1, -Slope), P(u0, Y, v0), P(u1, Y, v0), r1, r0);
        SlopeFace(P(0, 1, Slope), P(u0, Y, v1), P(u1, Y, v1), r1, r0);
        if (Hip)
        {
            SlopeFace(P(-Slope, 1, 0), P(u0, Y, v0), P(u0, Y, v1), r0, r0);
            SlopeFace(P(Slope, 1, 0), P(u1, Y, v0), P(u1, Y, v1), r1, r1);
        }
        else
        {
            int wall = TileFor(WallColor);
            o.Face(P(-1, 0, 0), WallColor, 1, wall, P(u0, Y, v0), P(u0, Y, v1), r0);
            o.Face(P(1, 0, 0), WallColor, 1, wall, P(u1, Y, v0), P(u1, Y, v1), r1);
        }
        o.Face(new Vec3(0, -1, 0), WallColor, 0.9, TileFor(WallColor),
            P(u0, Y, v0), P(u1, Y, v0), P(u1, Y, v1), P(u0, Y, v1));

        // Ridge cap: a slim prism over the ridge, 4 cm proud of both slopes.
        if (u1 - u0 - 2 * inset < 1e-6) return;
        const double half = 0.14, lift = 0.04;
        int wood = BuilderCatalog.TileIndex("wood_dark");
        double c0 = u0 + inset, c1 = u1 - inset, low = top + lift - half * Slope;
        o.Face(P(0, 1, -Slope), RidgeDefault, 1, wood,
            P(c0, low, mid - half), P(c1, low, mid - half), P(c1, top + lift, mid), P(c0, top + lift, mid));
        o.Face(P(0, 1, Slope), RidgeDefault, 1, wood,
            P(c0, low, mid + half), P(c1, low, mid + half), P(c1, top + lift, mid), P(c0, top + lift, mid));
        o.Face(P(-1, 0, 0), RidgeDefault, 1, wood,
            P(c0, low, mid - half), P(c0, low, mid + half), P(c0, top + lift, mid));
        o.Face(P(1, 0, 0), RidgeDefault, 1, wood,
            P(c1, low, mid - half), P(c1, low, mid + half), P(c1, top + lift, mid));
    }

    /// <summary>Distance along a ray to the roof, or null.</summary>
    public double? Raycast(Vec3 o, Vec3 d, double maxT)
    {
        // March to the first point inside the prism, then halve the last step.
        bool In(double t)
        {
            double y = o.Y + d.Y * t;
            return y >= Y && TopAt(o.X + d.X * t, o.Z + d.Z * t) is { } top && y <= top;
        }
        // Clip to the bounding box first so far rays stay cheap.
        double t0 = 0, t1 = maxT;
        foreach (var (p, v, lo, hi) in new[] { (o.X, d.X, A, B), (o.Y, d.Y, Y, Y + Rise), (o.Z, d.Z, C, D) })
        {
            if (Math.Abs(v) < 1e-9) { if (p < lo || p > hi) return null; continue; }
            double a = (lo - p) / v, b = (hi - p) / v;
            t0 = Math.Max(t0, Math.Min(a, b)); t1 = Math.Min(t1, Math.Max(a, b));
        }
        for (double t = t0 + 1e-6; t <= t1; t += 0.05)
            if (In(t))
            {
                double lo = Math.Max(t0, t - 0.05), hi = t;
                for (int i = 0; i < 8; i++) { double m = (lo + hi) / 2; if (In(m)) hi = m; else lo = m; }
                return hi;
            }
        return null;
    }

    /// <summary>The roof as a hollow shell of 0.5 m blocks, for games whose
    /// reader has no smooth roofs.</summary>
    public IEnumerable<(int x, int y, int z)> ShellCells()
    {
        const double c = Catalog.Cell;
        int y0 = (int)Math.Round(Y / c);
        bool In(int x, int y, int z) => y >= y0
            && TopAt((x + 0.5) * c, (z + 0.5) * c) is { } top && (y + 0.5) * c <= top;
        int y1 = (int)Math.Ceiling((Y + Rise) / c);
        for (int x = (int)Math.Floor(A / c); x <= (int)Math.Ceiling(B / c); x++)
            for (int z = (int)Math.Floor(C / c); z <= (int)Math.Ceiling(D / c); z++)
                for (int y = y0; y <= y1; y++)
                    if (In(x, y, z) && !(In(x + 1, y, z) && In(x - 1, y, z) && In(x, y + 1, z)
                        && In(x, y - 1, z) && In(x, y, z + 1) && In(x, y, z - 1)))
                        yield return (x, y, z);
    }

    /// <summary>Quarter turns about the origin, then a shift (metres).</summary>
    public RoofDef Turned(int r, double dx, double dy, double dz)
    {
        var (ax, az) = QuarterTurn.Point(X0, Z0, r);
        var (bx, bz) = QuarterTurn.Point(X1, Z1, r);
        bool swap = (r & 1) == 1;
        return this with
        {
            X0 = Math.Min(ax, bx) + dx, X1 = Math.Max(ax, bx) + dx,
            Z0 = Math.Min(az, bz) + dz, Z1 = Math.Max(az, bz) + dz, Y = Y + dy,
            RidgeAlongX = Hip ? null : swap ? !AlongX : AlongX,
        };
    }
}
