// The solid volume of a piece, as convex parts in its own space: a box, optionally cut by
// slopes (gables, ridges, hips). A door frame is two jambs and a lintel, so the way
// through is open; everything else is its box.
using System;
using System.Collections.Generic;

namespace ArtheriaCreate.Core;

/// <summary>Box cut by half-spaces: inside means Normal . p &lt;= Offset for each slope.</summary>
public sealed record PiecePart(LocalBox Box, (Vec3 Normal, double Offset)[] Slopes);

public static class PieceShape
{
    private static readonly (Vec3, double)[] NoSlopes = Array.Empty<(Vec3, double)>();
    private static readonly Dictionary<string, PiecePart[]> Cache = new();

    public static PiecePart[] Parts(string defId)
    {
        if (Cache.TryGetValue(defId, out var known)) return known;
        var d = Catalog.Pieces[defId];
        double x = d.Sx / 2, y = d.Sy / 2, z = d.Sz / 2;
        var box = new LocalBox(new(-x, -y, -z), new(x, y, z));
        PiecePart Cut(params (Vec3, double)[] slopes) => new(box, slopes);
        PiecePart Bar(Vec3 min, Vec3 max) => new(new LocalBox(min, max), NoSlopes);
        const double jamb = 0.1; // as MeshBuilder draws it
        return Cache[defId] = d.Shape switch
        {
            "gable" => new[] { Cut((new(2 * y, x, 0), x * y), (new(-2 * y, x, 0), x * y)) },
            "ridge" => new[] { Cut((new(0, z, 2 * y), z * y), (new(0, z, -2 * y), z * y)) },
            "hip" => new[] { Cut((new(y, x, 0), 0), (new(0, z, y), 0)) },
            "door" => new[]
            {
                Bar(new(-x, -y, -z), new(-x + jamb, y, z)),
                Bar(new(x - jamb, -y, -z), new(x, y, z)),
                Bar(new(-x, y - jamb, -z), new(x, y, z)),
            },
            _ => new[] { Cut() },
        };
    }

    /// <summary>Heights where the vertical line through (x, z) enters and leaves a part
    /// of a placed piece, or null if it misses.</summary>
    public static (double lo, double hi)? Column(PieceNode p, PiecePart part, double x, double z)
    {
        // p = o + ax*X + ay*Y + az*Z with orthonormal axes, so each face is linear in height.
        var o = BuildWorld.PieceTransform(p, new Vec3(0, 0, 0));
        var ax = BuildWorld.PieceTransform(p, new Vec3(1, 0, 0)) - o;
        var ay = BuildWorld.PieceTransform(p, new Vec3(0, 1, 0)) - o;
        var az = BuildWorld.PieceTransform(p, new Vec3(0, 0, 1)) - o;
        double dx = x - o.X, dz = z - o.Z, lo = double.MinValue, hi = double.MaxValue;
        bool Clip(Vec3 n, double offset)
        {
            // World direction of the local normal; keep n . local <= offset.
            double wx = ax.X * n.X + ay.X * n.Y + az.X * n.Z;
            double wy = ax.Y * n.X + ay.Y * n.Y + az.Y * n.Z;
            double wz = ax.Z * n.X + ay.Z * n.Y + az.Z * n.Z;
            double left = offset - wx * dx - wz * dz;
            if (Math.Abs(wy) < 1e-9) return left >= 0;
            if (wy > 0) hi = Math.Min(hi, left / wy); else lo = Math.Max(lo, left / wy);
            return lo < hi;
        }
        var (min, max) = (part.Box.Min, part.Box.Max);
        if (!Clip(new(1, 0, 0), max.X) || !Clip(new(-1, 0, 0), -min.X)
            || !Clip(new(0, 1, 0), max.Y) || !Clip(new(0, -1, 0), -min.Y)
            || !Clip(new(0, 0, 1), max.Z) || !Clip(new(0, 0, -1), -min.Z)) return null;
        foreach (var (n, offset) in part.Slopes) if (!Clip(n, offset)) return null;
        return (o.Y + lo, o.Y + hi);
    }
}
