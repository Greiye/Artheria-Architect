// Quarter turns about the origin for cells, edge walls, points and yaw.
// Turn 1 takes +x to +z, the same way as BuilderOps.StampKeys.
using System;

namespace ArtheriaCreate.Core;

public static class QuarterTurn
{
    public static int Mod(int r) => ((r % 4) + 4) % 4;

    public static (double x, double z) Point(double x, double z, int r) => Mod(r) switch
    {
        0 => (x, z), 1 => (-z, x), 2 => (-x, -z), _ => (z, -x),
    };

    public static (int x, int z) Cell(int x, int z, int r) => Mod(r) switch
    {
        0 => (x, z), 1 => (-z - 1, x), 2 => (-x - 1, -z - 1), _ => (z, -x - 1),
    };

    /// <summary>An edge wall after the turn. Flip is true when its -x/-z side
    /// ends up facing +x/+z, so the two paints have to trade places. That
    /// depends on the wall's axis as well as the turn.</summary>
    public static (int x, int z, int axis, bool flip) Wall(int x, int z, int axis, int r) =>
        (axis, Mod(r)) switch
        {
            (0, 1) => (-z, x, 1, true),
            (1, 1) => (-z - 1, x, 0, false),
            (0, 2) => (-x - 1, -z, 0, true),
            (1, 2) => (-x, -z - 1, 1, true),
            (0, 3) => (z, -x - 1, 1, false),
            (1, 3) => (z, -x, 0, true),
            _ => (x, z, axis, false),
        };

    /// <summary>Yaw turns +x toward -z, the other way from the turns above.</summary>
    public static double Yaw(double yaw, int r)
    {
        double y = yaw - Mod(r) * Math.PI / 2;
        return Mod(r) == 0 ? yaw : Math.IEEERemainder(y, 2 * Math.PI);
    }

    public static long Key(long k, int r, int dx, int dy, int dz)
    {
        if (k < 0)
        {
            var (x, y, z, a) = BuildWorld.UnEK(k);
            var (wx, wz, axis, _) = Wall(x, z, a, r);
            return BuildWorld.EK(wx + dx, y + dy, wz + dz, axis);
        }
        var (cx, cy, cz) = BuildWorld.UnK(k);
        var (nx, nz) = Cell(cx, cz, r);
        return BuildWorld.K(nx + dx, cy + dy, nz + dz);
    }
}
