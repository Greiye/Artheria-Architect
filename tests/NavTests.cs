// Walking tests: doors, stairs, furniture and headroom, on small hand-made buildings.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using ArtheriaCreate.Core;

public static class NavTests
{
    // 4 x 4 m room on the ground, thin walls 3 m high, no floor.
    private static BuildWorld Room()
    {
        var w = new BuildWorld();
        foreach (var (x0, z0, x1, z1) in new[] { (-4, -4, 4, -4), (-4, 4, 4, 4), (-4, -4, -4, 4), (4, -4, 4, 4) })
            w.Place(BuilderOps.WallRunKeys(x0, z0, x1, z1, 0, 6, thin: true), "stone");
        return w;
    }

    private static (List<Vec3>? path, double length) Walk(BuildWorld w, Vec3 from, Vec3 to,
        (Vec3, Vec3)[]? closed = null)
    {
        var nav = new NavGrid(w, new[] { from, to }, closed);
        int a = nav.Nearest(from, 0.4), b = nav.Nearest(to, 0.4);
        if (a < 0 || b < 0) return (null, 0);
        var ways = nav.WaysFrom(a);
        return ways.Reaches(b) ? (nav.PathTo(b, ways), ways.Distance[b]) : (null, 0);
    }

    // Does the drawn path cut through any wall box?
    private static bool Clips(BuildWorld w, List<Vec3> path)
    {
        for (int i = 1; i < path.Count; i++)
            for (double t = 0; t <= 1; t += 0.02)
            {
                var p = new Vec3(path[i - 1].X + (path[i].X - path[i - 1].X) * t, 0, path[i - 1].Z + (path[i].Z - path[i - 1].Z) * t);
                double y = path[i - 1].Y + (path[i].Y - path[i - 1].Y) * t + 1;
                foreach (long k in w.Walls.Keys)
                {
                    var (min, max) = w.BoxOf(new NodeKey(k, 0));
                    if (p.X > min.X && p.X < max.X && p.Z > min.Z && p.Z < max.Z && y > min.Y && y < max.Y) return true;
                }
            }
        return false;
    }

    public static void Run(Action<bool, string> check)
    {
        Vec3 inside = new(0, 0, 0), outside = new(0, 0, -5);
        var w = Room();
        check(Walk(w, inside, outside).path is null, "walk: a sealed room has no way out");
        w.Carve(BuilderOps.WallRunKeys(-1, 4, 1, 4, 0, 4, thin: true)); // 1 m door in the far wall
        var (path, length) = Walk(w, inside, outside);
        check(path is not null && length > 9 && !Clips(w, path) && path.Any(p => Math.Abs(p.Z - 2) < 0.3),
            $"walk: out by the door and round the house, not through the wall ({length:F1} m)");
        w.PlacePiece("doorFrame", "wood", new Vec3(0, 1, 2), 0);
        check(Walk(w, inside, outside).path is not null, "walk: a door frame leaves the doorway open");
        check(Walk(w, inside, outside, new[] { (new Vec3(-0.5, 0, 1.95), new Vec3(0.5, 2, 2.05)) }).path is null,
            "walk: a shut door blocks it");
        // The same doorway with a machine door on a lever.
        w.PlaceDecor(MachineCatalog.PartJson("mech_door", new Vec3(0, 0, 2), 0));
        w.PlaceDecor(MachineCatalog.PartJson("logic_lever", new Vec3(1.5, 0, 0), 0));
        int door = w.Decor[^2]!["id"]!.GetValue<int>(), lever = w.Decor[^1]!["id"]!.GetValue<int>();
        w.CycleLink(lever, door);
        var sim = new LogicSim(w);
        (Vec3, Vec3)[] Shut() => sim.ShutDoors().Select(d => (d.min, d.max)).ToArray();
        check(Walk(w, inside, outside, Shut()).path is null, "walk: a machine door blocks while shut");
        sim.Use(lever);
        for (int i = 0; i < 40; i++) sim.Update(0.05);
        check(!sim.ShutDoors().Any() && Walk(w, inside, outside, Shut()).path is not null,
            "walk: the lever opens the machine door and the way through");
        w.RemoveDecor(door);
        w.PlaceDecor(BuilderOps.DecorJson("chest", new Vec3(0, 0, 1.4), 0));
        check(Walk(w, inside, outside).path is null, "walk: a chest in the doorway blocks it, low as it is");

        w = Room();
        w.Carve(BuilderOps.WallRunKeys(-1, 4, 0, 4, 0, 4, thin: true));
        check(Walk(w, inside, outside).path is null, "walk: a half-metre gap is too narrow");
        w = Room();
        w.Carve(BuilderOps.WallRunKeys(-1, 4, 1, 4, 0, 3, thin: true));
        check(Walk(w, inside, outside).path is null, "walk: a 1.5 m opening is too low");

        // Upper floor at 2 m, reached by a stairs piece, by block stairs, or not at all.
        BuildWorld Storey()
        {
            var b = new BuildWorld();
            b.Place(Box(3, 0, 7, 4, 3, 8), "iron");  // a post
            b.Place(Box(-4, 3, 2, 4, 4, 8), "iron"); // slab, top at 2 m
            return b;
        }
        Vec3 below = new(0, 0, -3), up = new(0, 2, 2);
        check(Walk(Storey(), below, up).path is null, "walk: no stairs, no way up");
        w = Storey();
        w.PlacePiece("stairs", "wood", new Vec3(0, 0.86, 0), 0);
        (path, _) = Walk(w, below, up);
        check(path is not null && Enumerable.Range(1, path.Count - 1).All(i => Math.Abs(path[i].Y - path[i - 1].Y) < 0.3
            || Math.Abs(path[i].Y - path[i - 1].Y - (path[i].Z - path[i - 1].Z)) < 0.3),
            "walk: up a stairs piece, following its slope");
        w = Storey();
        w.Place(BuilderOps.StampKeys(BuilderCatalog.Stamps["stairsStamp"], -2, 0, -2, 0), "stone");
        check(Walk(w, below, up).path is not null, "walk: up block stairs");
        check(new NavGrid(Storey()).Nearest(new Vec3(0, 0, 2.5), 0.1) < 0,
            "walk: 1.5 m under the slab is too low to stand");
        w = new BuildWorld();
        w.PlaceDecor(BuilderOps.DecorJson("tavernStairs", new Vec3(0, 0, 0), 0));
        check(Walk(w, new Vec3(0, 0, 2.5), new Vec3(0, 1.5, -1)).path is not null, "walk: up the tavern stairs model");

        var hill = new NavGrid(new BuildWorld(), new Vec3[] { new(-6, 0, 0), new(6, 0, 0) }, null,
            (x, _) => x < 0 ? 0 : x < 4 ? x / 2 : 6);
        var climb = hill.WaysFrom(hill.Nearest(new Vec3(-6, 0, 0)));
        check(climb.Reaches(hill.Nearest(new Vec3(3, 1.5, 0))) && !climb.Reaches(hill.Nearest(new Vec3(6, 6, 0))),
            "walk: up a slope in the ground, not up a cliff");

        // Stations: stand on the right side of the wall, and report a boxed-in one.
        w = Room();
        w.PlaceDecor(BuilderOps.DecorJson("bed", new Vec3(0, 0, 0.75), 0)); // foot 0.25 m from the wall
        var bed = Stations.Derive(w).Single();
        var nav = new NavGrid(w, new[] { outside });
        check(nav.SpotFor(bed, nav.WaysFrom(nav.Nearest(outside))) < 0,
            "walk: a bed is not usable from outside through the wall");
        int spot = nav.SpotFor(bed, nav.WaysFrom(nav.Nearest(new Vec3(-1.5, 0, -1.5), 0.3)));
        check(spot >= 0 && Math.Abs(nav.PointOf(spot).X) < 1.9 && nav.PointOf(spot).Z < 1.9,
            "walk: with its foot against the wall, the pawn uses the bed from the side");

        string dir = Path.Combine(AppContext.BaseDirectory, "fixtures");
        foreach (string name in new[] { "tavern", "parkour-yard" })
        {
            var world = BuildingExport.Parse(File.ReadAllText(Path.Combine(dir, name + ".building.json"))).World;
            new NavGrid(world).WaysFrom(0); // warm up
            var sw = Stopwatch.StartNew();
            nav = new NavGrid(world);
            double built = sw.Elapsed.TotalMilliseconds;
            var ways = nav.WaysFrom(nav.Nearest(new Vec3(0, 0.5, -7)));
            Console.WriteLine($"PERF {name}: nav nodes={nav.NodeCount} buildMs={built:F1} floodMs={sw.Elapsed.TotalMilliseconds - built:F1}");
            if (name == "tavern")
                check(ways.Reaches(nav.Nearest(new Vec3(0, 0.5, 3))), "walk: from the tavern's start marker to its common room");
        }
    }

    private static List<NodeKey> Box(int x0, int y0, int z0, int x1, int y1, int z1)
    {
        var keys = new List<NodeKey>();
        for (int x = x0; x < x1; x++)
            for (int y = y0; y < y1; y++)
                for (int z = z0; z < z1; z++) keys.Add(NodeKey.Cell(x, y, z));
        return keys;
    }
}
