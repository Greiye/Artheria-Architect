// Where a person can walk in a building, and the shortest way there. Pure C#.
//
// The plan is sampled every 0.25 m. Each column keeps every height a body can stand at
// (ground, floors, stair treads, ramps), so storeys stack. A spot counts when a 0.28 m
// radius, 1.7 m tall body fits; neighbours connect when the step between them is at most
// 0.55 m, which is one block. Doorways, stairs pieces, block stairs and ramps all follow
// from that with no special cases. Furniture blocks at any height and is never a floor.
using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

public sealed class NavGrid
{
    public const double Spacing = 0.25, Radius = 0.28, Height = 1.7, StepUp = 0.55;
    private const double Margin = 3; // walkable ground kept around the building

    private enum Kind : byte { Inside, Near, Furniture }
    private readonly record struct Span(float Lo, float Hi, Kind Kind);

    private readonly int _x0, _z0, _w, _d;
    private readonly List<Span>?[] _spans;
    private readonly int[] _first;            // first node of each column, plus an end mark
    private readonly List<float> _y = new();  // node -> height
    private readonly List<int> _column = new(); // node -> column

    public int NodeCount => _y.Count;

    /// <param name="ground">Ground height at (x, z); level at 0 when left out.</param>
    /// <param name="closed">Extra boxes nobody walks through, such as shut doors.</param>
    /// <param name="reach">Points the grid must cover even if they lie outside.</param>
    public NavGrid(BuildWorld world, IEnumerable<Vec3>? reach = null,
        IEnumerable<(Vec3 min, Vec3 max)>? closed = null,
        Func<double, double, double>? ground = null)
    {
        double c = Catalog.Cell, x0 = 0, x1 = 0, z0 = 0, z1 = 0;
        bool any = false;
        void Cover(double ax, double az, double bx, double bz)
        {
            if (!any) { (x0, z0, x1, z1) = (ax, az, bx, bz); any = true; return; }
            x0 = Math.Min(x0, ax); z0 = Math.Min(z0, az); x1 = Math.Max(x1, bx); z1 = Math.Max(z1, bz);
        }

        // Runs of equal cells and walls become one long box each.
        var boxes = new List<(Vec3 min, Vec3 max)>();
        foreach (var (z, _, lo, hi, x, end) in Runs(world.Cells.Keys, k => { var (x, y, z) = BuildWorld.UnK(k); return (z, 0, x, y); }))
            boxes.Add((new(x * c, lo * c, z * c), new(end * c, hi * c, (z + 1) * c)));
        double t = world.Thin / 2;
        foreach (var (line, a, lo, hi, from, end) in Runs(world.Walls.Keys, k =>
                 { var (x, y, z, a) = BuildWorld.UnEK(k); return a == 0 ? (z, a, x, y) : (x, a, z, y); }))
            boxes.Add(a == 0
                ? (new(from * c, lo * c, line * c - t), new(end * c, hi * c, line * c + t))
                : (new(line * c - t, lo * c, from * c), new(line * c + t, hi * c, end * c)));
        foreach (var (min, max) in boxes) Cover(min.X, min.Z, max.X, max.Z);
        foreach (var p in world.Pieces.Values)
        {
            var (min, max) = world.PieceAabb(p);
            Cover(min.X, min.Z, max.X, max.Z);
        }
        foreach (var n in world.Decor)
            if (MeshBuilder.DecorBounds(n) is { } b) Cover(b.min.X, b.min.Z, b.max.X, b.max.Z);
        foreach (var p in reach ?? Array.Empty<Vec3>()) Cover(p.X, p.Z, p.X, p.Z);

        _x0 = (int)Math.Floor((x0 - Margin) / Spacing);
        _z0 = (int)Math.Floor((z0 - Margin) / Spacing);
        _w = (int)Math.Ceiling((x1 + Margin) / Spacing) - _x0 + 1;
        _d = (int)Math.Ceiling((z1 + Margin) / Spacing) - _z0 + 1;
        _spans = new List<Span>?[_w * _d];
        _first = new int[_w * _d + 1];

        var origin = new Vec3(0, 0, 0);
        foreach (var (min, max) in boxes) AddBox(new LocalBox(min, max), origin, 0, false);
        foreach (var p in world.Pieces.Values) AddPiece(world, p);
        foreach (var n in world.Decor)
            if (DecorShape.DefOf(n) is { } def)
                foreach (var box in DecorShape.SolidBoxes(def)) // shaped solids are stairs or caves: climbable
                    AddBox(box, DecorShape.PosOf((JsonObject)n!), DecorShape.YawOf((JsonObject)n!), def.Solids is null);
        foreach (var (min, max) in closed ?? Array.Empty<(Vec3, Vec3)>())
            AddBox(new LocalBox(min, max), origin, 0, true);

        for (int i = 0; i < _spans.Length; i++)
        {
            _first[i] = _y.Count;
            var spans = _spans[i];
            float soil = (float)(ground?.Invoke((i % _w + _x0) * Spacing, (i / _w + _z0) * Spacing) ?? 0);
            TryStand(i, soil, spans);
            if (spans is null) continue;
            spans.Sort((a, b) => a.Hi.CompareTo(b.Hi));
            foreach (var s in spans)
                if (s.Kind == Kind.Inside && s.Hi > soil + 0.01f && (_y.Count == _first[i] || s.Hi > _y[^1] + 0.01f))
                    TryStand(i, s.Hi, spans);
        }
        _first[^1] = _y.Count;
    }

    // Stack cells into columns, then join equal columns side by side along the line.
    private static List<(int line, int a, int lo, int hi, int from, int end)> Runs(
        IEnumerable<long> keys, Func<long, (int line, int a, int along, int y)> unpack)
    {
        var all = new List<(int line, int a, int along, int y)>();
        foreach (long k in keys) all.Add(unpack(k));
        all.Sort();
        var columns = new List<(int line, int a, int lo, int hi, int along)>();
        for (int i = 0; i < all.Count;)
        {
            var (line, a, along, y) = all[i];
            int top = y + 1;
            for (i++; i < all.Count && all[i] == (line, a, along, top); i++) top++;
            columns.Add((line, a, y, top, along));
        }
        columns.Sort();
        var runs = new List<(int, int, int, int, int, int)>();
        for (int i = 0; i < columns.Count;)
        {
            var (line, a, lo, hi, from) = columns[i];
            int end = from + 1;
            for (i++; i < columns.Count && columns[i] == (line, a, lo, hi, end); i++) end++;
            runs.Add((line, a, lo, hi, from, end));
        }
        return runs;
    }

    private void Add(int column, double lo, double hi, Kind kind) =>
        (_spans[column] ??= new()).Add(new Span((float)lo, (float)hi, kind));

    private IEnumerable<(int column, double x, double z)> Columns(double x0, double z0, double x1, double z1)
    {
        int ax = Math.Max(0, (int)Math.Ceiling((x0 - Radius) / Spacing) - _x0);
        int bx = Math.Min(_w - 1, (int)Math.Floor((x1 + Radius) / Spacing) - _x0);
        int az = Math.Max(0, (int)Math.Ceiling((z0 - Radius) / Spacing) - _z0);
        int bz = Math.Min(_d - 1, (int)Math.Floor((z1 + Radius) / Spacing) - _z0);
        for (int z = az; z <= bz; z++)
            for (int x = ax; x <= bx; x++)
                yield return (z * _w + x, (x + _x0) * Spacing, (z + _z0) * Spacing);
    }

    private void AddBox(LocalBox box, Vec3 pos, double yaw, bool furniture)
    {
        double x0 = double.MaxValue, z0 = double.MaxValue, x1 = double.MinValue, z1 = double.MinValue;
        for (int i = 0; i < 4; i++)
        {
            var p = DecorShape.ToWorld(new Vec3((i & 1) != 0 ? box.Max.X : box.Min.X, 0,
                (i & 2) != 0 ? box.Max.Z : box.Min.Z), pos, yaw);
            x0 = Math.Min(x0, p.X); x1 = Math.Max(x1, p.X); z0 = Math.Min(z0, p.Z); z1 = Math.Max(z1, p.Z);
        }
        double cos = Math.Cos(yaw), sin = Math.Sin(yaw);
        foreach (var (column, x, z) in Columns(x0, z0, x1, z1))
        {
            double wx = x - pos.X, wz = z - pos.Z, lx = cos * wx - sin * wz, lz = sin * wx + cos * wz;
            double dx = Math.Max(0, Math.Max(box.Min.X - lx, lx - box.Max.X));
            double dz = Math.Max(0, Math.Max(box.Min.Z - lz, lz - box.Max.Z));
            double gap = dx * dx + dz * dz;
            if (gap >= Radius * Radius) continue;
            Add(column, pos.Y + box.Min.Y, pos.Y + box.Max.Y,
                furniture ? Kind.Furniture : gap < 1e-9 ? Kind.Inside : Kind.Near);
        }
    }

    // Tilted boards: test the body's centre and two rings around it.
    private static readonly (double x, double z)[] Rings = MakeRings();

    private static (double, double)[] MakeRings()
    {
        var pts = new (double, double)[16];
        for (int i = 0; i < 16; i++)
        {
            double r = i < 8 ? Radius - 0.001 : Radius / 2, a = i % 8 * Math.PI / 4;
            pts[i] = (Math.Cos(a) * r, Math.Sin(a) * r);
        }
        return pts;
    }

    private void AddPiece(BuildWorld world, PieceNode p)
    {
        if (Catalog.Pieces[p.DefId].Passable) return;
        var (min, max) = world.PieceAabb(p);
        foreach (var part in PieceShape.Parts(p.DefId))
            foreach (var (column, x, z) in Columns(min.X, min.Z, max.X, max.Z))
            {
                if (PieceShape.Column(p, part, x, z) is { } mid) Add(column, mid.lo, mid.hi, Kind.Inside);
                double lo = double.MaxValue, hi = double.MinValue;
                foreach (var (rx, rz) in Rings)
                    if (PieceShape.Column(p, part, x + rx, z + rz) is { } s)
                    { lo = Math.Min(lo, s.lo); hi = Math.Max(hi, s.hi); }
                if (hi > lo) Add(column, lo, hi, Kind.Near);
            }
    }

    private void TryStand(int column, float y, List<Span>? spans)
    {
        foreach (var s in spans ?? new())
        {
            if (s.Lo >= y + Height) continue;
            // A block beside the feet may be stepped onto; anything else has to clear them.
            if (s.Hi > y + (s.Kind == Kind.Near ? StepUp : 0.02)) return;
        }
        _y.Add(y);
        _column.Add(column);
    }

    public Vec3 PointOf(int node) => new((_column[node] % _w + _x0) * Spacing, _y[node],
        (_column[node] / _w + _z0) * Spacing);

    private int ColumnAt(double x, double z)
    {
        int cx = (int)Math.Round(x / Spacing) - _x0, cz = (int)Math.Round(z / Spacing) - _z0;
        return cx < 0 || cz < 0 || cx >= _w || cz >= _d ? -1 : cz * _w + cx;
    }

    /// <summary>Closest standable node to a point, or -1. Height counts double, so
    /// someone upstairs is not matched with the floor below.</summary>
    public int Nearest(Vec3 at, double within = double.MaxValue)
    {
        int best = -1;
        double bestD = within < 1e6 ? within * within : double.MaxValue;
        for (int n = 0; n < _y.Count; n++)
        {
            var p = PointOf(n) - at;
            double d = p.X * p.X + p.Z * p.Z + 4 * p.Y * p.Y;
            if (d <= bestD) { bestD = d; best = n; }
        }
        return best;
    }

    /// <summary>Every way out of one node: walking distance and the node before.</summary>
    public sealed class Ways
    {
        public required int From;
        public required float[] Distance; // PositiveInfinity = no way
        public required int[] Previous;
        public bool Reaches(int node) => node >= 0 && !float.IsPositiveInfinity(Distance[node]);
    }

    public Ways WaysFrom(int start)
    {
        var dist = new float[_y.Count];
        var prev = new int[_y.Count];
        Array.Fill(dist, float.PositiveInfinity);
        Array.Fill(prev, -1);
        var open = new PriorityQueue<int, float>();
        dist[start] = 0;
        open.Enqueue(start, 0);
        while (open.TryDequeue(out int n, out float d))
        {
            if (d > dist[n]) continue;
            int cx = _column[n] % _w, cz = _column[n] / _w;
            for (int dz = -1; dz <= 1; dz++)
                for (int dx = -1; dx <= 1; dx++)
                {
                    int nx = cx + dx, nz = cz + dz;
                    if ((dx == 0 && dz == 0) || nx < 0 || nz < 0 || nx >= _w || nz >= _d) continue;
                    int col = nz * _w + nx;
                    for (int m = _first[col]; m < _first[col + 1]; m++)
                    {
                        float rise = Math.Abs(_y[m] - _y[n]);
                        if (rise > StepUp) continue;
                        float next = d + (dx != 0 && dz != 0 ? 0.35355f : 0.25f) + rise * 0.5f;
                        if (next >= dist[m]) continue;
                        dist[m] = next;
                        prev[m] = n;
                        open.Enqueue(m, next);
                    }
                }
        }
        return new Ways { From = start, Distance = dist, Previous = prev };
    }

    /// <summary>Where to stand to use a station: the reachable spot closest to its
    /// approach point, on the same side of any wall as the furniture. -1 = no way.</summary>
    public int SpotFor(Station station, Ways ways)
    {
        const double reach = 1.5;
        int best = -1;
        double bestD = reach * reach;
        var a = station.Approach;
        foreach (var (column, x, z) in Columns(a.X - reach, a.Z - reach, a.X + reach, a.Z + reach))
        {
            double d = (x - a.X) * (x - a.X) + (z - a.Z) * (z - a.Z);
            if (d > bestD) continue;
            for (int n = _first[column]; n < _first[column + 1]; n++)
                if (Math.Abs(_y[n] - a.Y) <= 0.6 && ways.Reaches(n) && InSight(PointOf(n), station.Pos))
                    (best, bestD) = (n, d);
        }
        return best;
    }

    private bool InSight(Vec3 from, Vec3 to)
    {
        double y = from.Y + 1.2;
        int steps = (int)Math.Ceiling(Math.Sqrt(Math.Pow(to.X - from.X, 2) + Math.Pow(to.Z - from.Z, 2)) / 0.1);
        for (int i = 1; i < steps; i++)
        {
            int col = ColumnAt(from.X + (to.X - from.X) * i / steps, from.Z + (to.Z - from.Z) * i / steps);
            if (col < 0 || _spans[col] is not { } spans) continue;
            foreach (var s in spans)
                if (s.Kind == Kind.Inside && s.Lo < y && s.Hi > y) return false;
        }
        return true;
    }

    /// <summary>Corner points from the start to a reached node, straightened where the
    /// ground between them is clear and even.</summary>
    public List<Vec3> PathTo(int node, Ways ways)
    {
        var raw = new List<Vec3>();
        for (int n = node; n >= 0; n = ways.Previous[n]) raw.Add(PointOf(n));
        raw.Reverse();
        var path = new List<Vec3> { raw[0] };
        for (int i = 0; i < raw.Count - 1;)
        {
            int j = i + 1;
            while (j + 1 < raw.Count && Walkable(raw[i], raw[j + 1])) j++;
            path.Add(raw[j]);
            i = j;
        }
        return path;
    }

    private bool Walkable(Vec3 a, Vec3 b)
    {
        var d = b - a;
        int steps = Math.Max(1, (int)Math.Ceiling(Math.Sqrt(d.X * d.X + d.Z * d.Z) / 0.1));
        for (int i = 0; i <= steps; i++)
        {
            double t = (double)i / steps, y = a.Y + d.Y * t;
            int col = ColumnAt(a.X + d.X * t, a.Z + d.Z * t);
            if (col < 0) return false;
            bool level = false;
            for (int n = _first[col]; n < _first[col + 1] && !level; n++) level = Math.Abs(_y[n] - y) < 0.14;
            if (!level) return false;
        }
        return true;
    }
}
