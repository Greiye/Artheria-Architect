// Machine parts and signals (core/LogicSim.cs, core/MachineCatalog.cs).
using System;
using System.Diagnostics;
using System.Linq;
using System.Text.Json.Nodes;
using ArtheriaCreate.Core;

static class LogicTests
{
    // Parts stand on the ground, a metre apart: mounting is tested separately.
    private static int Add(BuildWorld w, string type) =>
        w.PlaceDecor(MachineCatalog.Parts.ContainsKey(type)
            ? MachineCatalog.PartJson(type, new Vec3(w.Decor.Count, 0, 0), 0)
            : BuilderOps.DecorJson(type, new Vec3(w.Decor.Count, 0, 0), 0));

    private static void Run(LogicSim s, double seconds)
    {
        for (int i = 0; i < (int)Math.Round(seconds / LogicSim.StepSeconds); i++)
            s.Update(LogicSim.StepSeconds);
    }

    public static void All(Action<bool, string> check)
    {
        Gates(check); Memory(check); Timers(check); Doors(check); Editing(check); Scale(check);
    }

    private static void Gates(Action<bool, string> check)
    {
        foreach (var (type, want) in new[]
                 {
                     ("logic_and", "0001"), ("logic_or", "0111"),
                     ("logic_xor", "0110"), ("logic_not", "1000"),
                 })
            foreach (bool inv in new[] { false, true })
            {
                var w = new BuildWorld();
                int a = Add(w, "logic_lever"), b = Add(w, "logic_lever"), g = Add(w, type);
                w.CycleLink(a, g); w.CycleLink(b, g);
                if (inv) w.SetDecorField(g, "inv", true);
                var s = new LogicSim(w);
                string got = "";
                foreach (var (x, y) in new[] { (false, false), (false, true), (true, false), (true, true) })
                {
                    if (s.Signal(a) != x) s.Use(a);
                    if (s.Signal(b) != y) s.Use(b);
                    Run(s, 0.1);
                    got += s.Signal(g) ? '1' : '0';
                }
                string expect = inv ? string.Concat(want.Select(c => c == '1' ? '0' : '1')) : want;
                check(got == expect, $"logic: {type}{(inv ? " inverted" : "")} truth table ({got})");
            }
        var lone = new BuildWorld();
        int and = Add(lone, "logic_and");
        var ls = new LogicSim(lone);
        Run(ls, 0.2);
        check(!ls.Signal(and), "logic: AND with no inputs stays off");
    }

    private static void Memory(Action<bool, string> check)
    {
        var w = new BuildWorld();
        int set = Add(w, "logic_button"), reset = Add(w, "logic_button"), latch = Add(w, "logic_latch");
        check(w.CycleLink(set, latch) == "", "links: first click on a latch is set");
        w.CycleLink(reset, latch);
        check(w.CycleLink(reset, latch) == "reset", "links: second click on a latch is reset");
        var s = new LogicSim(w);
        s.Use(set); Run(s, 3);
        check(s.Signal(latch) && !s.Signal(set), "logic: latch holds after the button releases");
        s.Use(set); s.Use(reset); Run(s, 0.1);
        check(!s.Signal(latch), "logic: reset wins over set");

        // Saved state: a set latch is still set after save and load.
        s = new LogicSim(w);
        Run(s, 1.2); s.Use(set); Run(s, 3);
        var again = new BuildWorld();
        again.Load((JsonObject)JsonNode.Parse(w.Serialize().ToJsonString())!);
        check(again.Links.SequenceEqual(w.Links), "links: survive save and load, ports included");
        var s2 = new LogicSim(again);
        Run(s2, 0.5);
        check(s2.Signal(latch), "logic: latch state survives save and load");

        // Loading is not a signal: NOT -> toggle must not flip as the NOT comes up.
        var q = new BuildWorld();
        int not = Add(q, "logic_not"), tog = Add(q, "logic_toggle"), pulse = Add(q, "logic_pulse");
        q.CycleLink(not, tog); q.CycleLink(not, pulse);
        var qs = new LogicSim(q);
        Run(qs, 0.5);
        check(qs.Signal(not) && !qs.Signal(tog) && !qs.Signal(pulse),
            "logic: loading does not trip toggles or pulses");

        var t = new BuildWorld();
        int lever = Add(t, "logic_lever"), flip = Add(t, "logic_toggle");
        t.CycleLink(lever, flip);
        var ts = new LogicSim(t);
        string got = "";
        for (int i = 0; i < 4; i++) { ts.Use(lever); Run(ts, 0.1); got += ts.Signal(flip) ? '1' : '0'; }
        check(got == "1100", $"logic: toggle flips on each rising input ({got})");
    }

    private static void Timers(Action<bool, string> check)
    {
        var w = new BuildWorld();
        int lever = Add(w, "logic_lever"), delay = Add(w, "logic_delay"), pulse = Add(w, "logic_pulse");
        w.CycleLink(lever, delay); w.CycleLink(lever, pulse);
        var s = new LogicSim(w);
        s.Use(lever); Run(s, 0.5);
        check(!s.Signal(delay) && s.Signal(pulse), "timers: delay waits, pulse is immediate");
        Run(s, 0.7);
        check(s.Signal(delay) && !s.Signal(pulse), "timers: delay passes and pulse ends after 1 s");
        s.Use(lever); Run(s, 0.4); s.Use(lever); Run(s, 1.5);
        check(s.Signal(delay), "timers: a gap shorter than the delay is ignored");
        w.SetDecorField(delay, "time", 5.0);
        check(new LogicSim(w).TimeOf(delay) == 5, "timers: set time is read from the part");

        // Clock: NOT -> delay -> NOT. Runs for ever, never hangs.
        var c = new BuildWorld();
        int not = Add(c, "logic_not"), d = Add(c, "logic_delay");
        c.CycleLink(not, d); c.CycleLink(d, not);
        var cs = new LogicSim(c);
        int flips = 0; bool last = cs.Signal(not);
        for (int i = 0; i < 400; i++) { cs.Step(); if (cs.Signal(not) != last) { flips++; last = !last; } }
        check(flips is >= 16 and <= 20, $"timers: feedback loop is a steady clock ({flips} flips in 20 s)");

        // Editing elsewhere must not restart a running timer.
        var k = new BuildWorld();
        int b = Add(k, "logic_button");
        var ks = new LogicSim(k);
        ks.Use(b); Run(ks, 0.6);
        Add(k, "logic_lever");
        ks = new LogicSim(k, false, ks);
        check(ks.Signal(b), "timers: a held button survives an edit");
        Run(ks, 0.5);
        check(!ks.Signal(b), "timers: and still releases on time");
    }

    private static void Doors(Action<bool, string> check)
    {
        var w = new BuildWorld();
        int plate = Add(w, "logic_plate"), door = Add(w, "mech_door");
        int night = Add(w, "logic_night"), torch = Add(w, "torch"), free = Add(w, "torch");
        w.CycleLink(plate, door); w.CycleLink(night, torch);
        var s = new LogicSim(w);
        s.SetPressed(plate, true); Run(s, 1);
        check(s.Openness(door) == 1 && !s.Moving.Any(), "doors: open while the plate is pressed");
        s.SetBlocked(door, true); s.SetPressed(plate, false); Run(s, 2);
        check(s.Openness(door) == 1, "doors: never shut on someone in the way");
        s.SetBlocked(door, false); Run(s, 1);
        check(s.Openness(door) == 0, "doors: shut once the way is clear");
        s.SetPressed(plate, true); Run(s, 1); s.SetPressed(plate, false); Run(s, 0.3);
        double half = s.Openness(door);
        s.SetBlocked(door, true); Run(s, 1);
        check(half is > 0 and < 1 && Math.Abs(s.Openness(door) - half) < 0.1,
            "doors: someone stepping in stops a closing door");
        check(!s.LightOn(torch) && s.LightOn(free), "lights: a linked torch follows its signal, others stay lit");
        s.SetNight(true); Run(s, 0.1);
        check(s.LightOn(torch), "lights: night sensor lights the torch");
        check(!s.Use(door) && !s.Use(plate) && !s.Use(999), "use: only levers and buttons can be used");
    }

    private static void Editing(Action<bool, string> check)
    {
        var w = new BuildWorld();
        int a = Add(w, "logic_lever"), d = Add(w, "mech_door"), t = Add(w, "table");
        check(w.LinkProblem(a, d) is null && w.LinkProblem(d, a) is not null
              && w.LinkProblem(a, a) is not null && w.LinkProblem(a, t) is not null
              && w.LinkProblem(a, 99) is not null, "links: only output to input");
        w.CycleLink(a, d);
        check(w.Links.Count == 1 && w.CycleLink(a, d) is null && w.Links.Count == 0,
            "links: linking again removes the link");
        w.Undo();
        check(w.Links.Count == 1, "links: undo brings a link back");
        w.RemoveDecor(a);
        check(w.Links.Count == 0, "links: removing a part removes its links");
        w.Undo();
        check(w.Links.Count == 1 && w.Decor.Count == 3, "links: undo restores part and links in one step");
        w.Redo();
        check(w.Links.Count == 0 && w.Decor.Count == 2, "links: redo removes both again");

        var u = new BuildWorld();
        int lv = Add(u, "logic_lever");
        Add(u, "torch");
        new LogicSim(u).Use(lv);
        u.Undo();
        check(u.Decor.Count == 1 && new LogicSim(u).Signal(lv), "undo: an edit's undo leaves levers as they stand");

        // Mounting: a lever on a wall goes when the wall goes.
        var m = new BuildWorld();
        m.Place(BuilderOps.WallRunKeys(0, 0, 4, 0, 0, 6, thin: true), "stone");
        int lever = m.PlaceDecor(MachineCatalog.PartJson("logic_lever",
            new Vec3(1.25, 1.25, 0.075), 0, onWall: true));
        int door = m.PlaceDecor(MachineCatalog.PartJson("mech_door", new Vec3(5, 0, 0), 0));
        m.CycleLink(lever, door);
        m.Paint(new[] { NodeKey.Wall(2, 2, 0, 0) }, "#ffffff");
        check(m.Decor.Count == 2, "mounting: unrelated edits leave parts alone");
        m.Carve(BuilderOps.WallRunKeys(0, 0, 4, 0, 0, 1, thin: true));
        check(m.Decor.Count == 1 && m.Links.Count == 0, "mounting: a collapsing wall takes its lever and links");
        m.Undo();
        check(m.Decor.Count == 2 && m.Links.Count == 1 && m.Walls.Count == 24,
            "mounting: undo restores wall, lever and link together");

        check(MeshBuilder.BuildAll(m).Values.Sum(x => x.Triangles)
              == MeshBuilder.BuildAll(WithoutDecor(m)).Values.Sum(x => x.Triangles),
            "render: machine parts are not baked into the building mesh");
        check(BuilderOps.Cost(m) - BuilderOps.Cost(WithoutDecor(m)) == 50, "cost: machine parts are counted");
        var file = BuildingExport.Parse(BuildingExport.ExportJson(
            new BuildingFileData { Name = "Gate", World = m }, ExportTarget.Delver));
        check(file.World.Links.Count == 1 && file.World.Decor.Count == 2, "export: parts and links are in the building file");
        var bad = (JsonObject)JsonNode.Parse(m.Serialize().ToJsonString())!;
        bad["links"] = new JsonArray(new JsonArray(lever, 77), new JsonArray(door, lever), new JsonArray(lever, door));
        var bw = new BuildWorld(); bw.Load(bad);
        check(bw.Links.Count == 1, "load: broken links are dropped");
    }

    private static BuildWorld WithoutDecor(BuildWorld w)
    {
        var json = (JsonObject)JsonNode.Parse(w.Serialize().ToJsonString())!;
        json["decor"] = new JsonArray();
        var o = new BuildWorld(); o.Load(json);
        return o;
    }

    private static void Scale(Action<bool, string> check)
    {
        // 1,000 gates in chains of 10 behind 100 levers.
        var decor = new JsonArray(); var links = new JsonArray();
        int id = 0;
        for (int c = 0; c < 100; c++)
            for (int i = 0; i <= 10; i++)
            {
                var p = MachineCatalog.PartJson(i == 0 ? "logic_lever" : "logic_not", new Vec3(c, 0, i), 0);
                p["id"] = ++id;
                decor.Add(p);
                if (i > 0) links.Add(new JsonArray(id - 1, id));
            }
        var w = new BuildWorld();
        w.Load(new JsonObject { ["decor"] = decor, ["links"] = links });
        var s = new LogicSim(w);
        Run(s, 1);
        long before = s.Evaluations;
        var sw = Stopwatch.StartNew();
        const int frames = 60000;
        for (int i = 0; i < frames; i++) s.Update(1.0 / 60);
        double idle = sw.Elapsed.TotalMilliseconds * 1000 / frames;
        check(s.Evaluations == before, "scale: 1,000 idle gates are never evaluated");
        for (int l = 0; l < 100; l++) s.Use(1 + l * 11);
        sw.Restart();
        Run(s, 1);
        double busy = sw.Elapsed.TotalMilliseconds;
        check(s.Evaluations - before == 1000, $"scale: flipping 100 levers evaluates each gate once ({s.Evaluations - before})");
        Console.WriteLine($"PERF logic: 1,000 gates idle {idle:F3} us/frame; all 1,000 flip in {busy:F2} ms total");
    }
}
