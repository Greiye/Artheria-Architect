// LogicSim: runs the on/off signals between machine parts. Pure C#, no Godot
// types. 20 steps a second, one step of delay per gate: every gate reads the
// outputs of the previous step, so feedback loops become clocks and can never
// hang. Event driven: only parts whose inputs changed (or whose timer ran
// out) are evaluated, so an idle circuit evaluates nothing.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;

namespace ArtheriaCreate.Core;

/// <summary>Output of From feeds Port of To. Port is "" except "reset" on a latch.</summary>
public readonly record struct LogicLink(int From, int To, string Port = "");

public sealed class LogicSim
{
    public const double StepSeconds = 0.05;

    private sealed class Node
    {
        public int Id;
        public string Type = "";
        public MachineDef? Def;          // null = a light
        public JsonObject Json = null!;
        public readonly List<int> In = new(), Reset = new(), Out = new(); // node indices
        public bool Invert;
        public double Time;
        public bool State;               // before inversion
        public bool Output;
        public bool PrevIn;              // edge detection
        public long Due = -1;            // step at which the running timer ends
        public double Open;              // 0 shut .. 1 open
        public bool Blocked;
        public (Vec3 min, Vec3 max) Box;
    }

    private readonly List<Node> _nodes = new();
    private readonly Dictionary<int, int> _index = new();
    private HashSet<int> _dirty = new();
    private readonly PriorityQueue<int, long> _timers = new();
    private readonly HashSet<int> _moving = new();
    private long _step;
    private double _acc;
    private bool _night;

    /// <summary>Gates evaluated so far (for tests and the perf readout).</summary>
    public long Evaluations { get; private set; }
    /// <summary>Goes up whenever a visible signal or light changes.</summary>
    public int Version { get; private set; }
    public int Count => _nodes.Count;
    /// <summary>Ids of doors that are part-way.</summary>
    public IEnumerable<int> Moving => _moving.Select(i => _nodes[i].Id);

    /// <summary>previous: the sim before an edit; running state carries over.</summary>
    public LogicSim(BuildWorld world, bool night = false, LogicSim? previous = null)
    {
        _night = night;
        if (previous is not null) { _step = previous._step; _acc = previous._acc; }
        foreach (var n in world.Decor)
        {
            if (n is not JsonObject d || d["id"] is null) continue;
            string? type = MachineCatalog.TypeOf(d);
            var def = MachineCatalog.DefOf(d);
            if (type is null || (def is null && !MachineCatalog.IsLight(type))) continue;
            var node = new Node
            {
                Id = d["id"]!.GetValue<int>(), Type = type, Def = def, Json = d,
                Invert = Flag(d, "inv"),
                Time = d["time"] is JsonValue t && t.TryGetValue<double>(out var secs) && secs > 0
                    ? secs : def?.Time ?? 0,
            };
            if (MeshBuilder.DecorBounds(d) is { } b) node.Box = (b.min, b.max);
            if (def?.Stored == true) node.State = Flag(d, "on");
            _index[node.Id] = _nodes.Count;
            _nodes.Add(node);
        }
        foreach (var l in world.Links)
        {
            if (!_index.TryGetValue(l.From, out int a) || !_index.TryGetValue(l.To, out int b)) continue;
            (l.Port == "reset" ? _nodes[b].Reset : _nodes[b].In).Add(a);
            _nodes[a].Out.Add(b);
        }
        var carried = new HashSet<int>();
        if (previous is not null)
            for (int i = 0; i < _nodes.Count; i++)
            {
                var n = _nodes[i];
                if (!previous._index.TryGetValue(n.Id, out int pi)) continue;
                var p = previous._nodes[pi];
                if (p.Type != n.Type) continue;
                carried.Add(i);
                if (n.Def?.Stored != true) n.State = p.State;
                n.PrevIn = p.PrevIn; n.Open = p.Open; n.Due = p.Due; n.Blocked = p.Blocked;
                if (n.Due >= 0) _timers.Enqueue(i, n.Due);
            }
        foreach (var n in _nodes) n.Output = n.State ^ n.Invert;
        Settle(carried);
    }

    private static bool Flag(JsonObject d, string key) =>
        d[key] is JsonValue v && v.TryGetValue<bool>(out var b) && b;

    /// <summary>Loading must not look like someone pulled a lever: let plain
    /// gates reach a steady state first, then arm the parts that react to a
    /// change. New doors start where their input says.</summary>
    private void Settle(HashSet<int> carried)
    {
        var queue = new HashSet<int>(Enumerable.Range(0, _nodes.Count));
        for (int guard = _nodes.Count + 2; guard > 0 && queue.Count > 0; guard--)
        {
            var changed = new List<int>();
            foreach (int i in queue)
            {
                var n = _nodes[i];
                bool s = n.Def?.Kind switch
                {
                    MachineKind.And or MachineKind.Or or MachineKind.Xor or MachineKind.Not => Gate(n),
                    MachineKind.NightSensor => _night,
                    MachineKind.Delay when !carried.Contains(i) => Any(n.In),
                    _ => n.State,
                };
                if (s != n.State) { n.State = s; changed.Add(i); }
            }
            queue.Clear();
            foreach (int i in changed)
            {
                var n = _nodes[i];
                n.Output = n.State ^ n.Invert;
                queue.UnionWith(n.Out);
            }
        }
        for (int i = 0; i < _nodes.Count; i++)
        {
            var n = _nodes[i];
            if (!carried.Contains(i)) n.PrevIn = Any(n.In);
            if (n.Def is null || n.Def.Moves)
            {
                n.State = Any(n.In);
                if (n.Def is not null && !carried.Contains(i)) n.Open = Target(n);
            }
            if (n.Def?.Moves == true && n.Open != Target(n)) _moving.Add(i);
        }
        _dirty = Enumerable.Range(0, _nodes.Count).ToHashSet();
    }

    // ---------- queries ----------
    private Node? Find(int id) => _index.TryGetValue(id, out int i) ? _nodes[i] : null;
    /// <summary>The signal a part sends; for doors and lights, the signal it receives.</summary>
    public bool Signal(int id) => Find(id) is { } n && (n.Def is { HasOutput: true } ? n.Output : n.State);
    /// <summary>A torch or lantern burns unless a link holds it off.</summary>
    public bool LightOn(int id) => Find(id) is not { } n || n.In.Count == 0 || n.State;
    public double Openness(int id) => Find(id)?.Open ?? 0;
    /// <summary>Doors a body can't get through right now, with their boxes.</summary>
    public IEnumerable<(int id, Vec3 min, Vec3 max)> ShutDoors() =>
        _nodes.Where(n => n.Def?.Moves == true && n.Open < 0.9).Select(n => (n.Id, n.Box.min, n.Box.max));
    public double TimeOf(int id) => Find(id)?.Time ?? 0;

    /// <summary>Space that must be clear before a door may shut: a swing door
    /// needs its whole arc, a portcullis only the ground under it.</summary>
    public (Vec3 min, Vec3 max) ClearZone(int id)
    {
        if (Find(id) is not { Def: { Moves: true } def } n) return default;
        double pad = def.Kind == MachineKind.Door ? def.W : 0.3;
        return (n.Box.min - new Vec3(pad, 0, pad), n.Box.max + new Vec3(pad, 0, pad));
    }

    // ---------- inputs ----------
    /// <summary>Pull a lever or press a button. False for anything else.</summary>
    public bool Use(int id)
    {
        if (!_index.TryGetValue(id, out int i) || _nodes[i].Def is not { Usable: true } def) return false;
        var n = _nodes[i];
        if (def.Kind == MachineKind.Lever) Set(i, !n.State);
        else { Set(i, true); Arm(i); }
        return true;
    }

    /// <summary>Someone is (or is no longer) on a pressure plate.</summary>
    public void SetPressed(int id, bool on)
    {
        if (_index.TryGetValue(id, out int i) && _nodes[i].Def?.Kind == MachineKind.Plate) Set(i, on);
    }

    public void SetNight(bool night)
    {
        if (_night == night) return;
        _night = night;
        for (int i = 0; i < _nodes.Count; i++)
            if (_nodes[i].Def?.Kind == MachineKind.NightSensor) Set(i, night);
    }

    /// <summary>Someone stands in the door's clear zone: it will not shut on them.</summary>
    public void SetBlocked(int id, bool blocked)
    {
        if (!_index.TryGetValue(id, out int i) || _nodes[i].Def?.Moves != true
            || _nodes[i].Blocked == blocked) return;
        _nodes[i].Blocked = blocked;
        if (_nodes[i].Open != Target(_nodes[i])) _moving.Add(i);
    }

    // ---------- time ----------
    public void Update(double dt)
    {
        _acc = Math.Min(_acc + dt, 0.5); // after a hitch, skip ahead rather than spiral
        while (_acc >= StepSeconds - 1e-9) { _acc -= StepSeconds; Step(); }
        if (_moving.Count > 0) Move(dt);
    }

    /// <summary>One logic step.</summary>
    public void Step()
    {
        _step++;
        while (_timers.TryPeek(out int t, out long due) && due <= _step)
        {
            _timers.Dequeue();
            if (_nodes[t].Due == due) _dirty.Add(t);  // else re-armed or cancelled
        }
        if (_dirty.Count == 0) return;
        var work = _dirty;
        _dirty = new HashSet<int>();
        var results = new List<(int i, bool state)>(work.Count);
        foreach (int i in work) { results.Add((i, Evaluate(i))); Evaluations++; }
        foreach (var (i, state) in results) Set(i, state);
    }

    private void Move(double dt)
    {
        foreach (int i in _moving.ToArray())
        {
            var n = _nodes[i];
            double target = Target(n), d = dt / n.Def!.Travel;
            // Blocked while shutting: hold still where it is.
            if (target < n.Open && n.Blocked) { _moving.Remove(i); continue; }
            n.Open = target > n.Open ? Math.Min(target, n.Open + d) : Math.Max(target, n.Open - d);
            if (n.Open == target) _moving.Remove(i);
        }
    }

    // ---------- evaluation ----------
    private bool Any(List<int> inputs)
    {
        foreach (int i in inputs) if (_nodes[i].Output) return true;
        return false;
    }

    private bool Gate(Node n)
    {
        int on = 0;
        foreach (int i in n.In) if (_nodes[i].Output) on++;
        return n.Def!.Kind switch
        {
            MachineKind.And => n.In.Count > 0 && on == n.In.Count,
            MachineKind.Or => on > 0,
            MachineKind.Xor => on % 2 == 1,
            _ => on == 0,
        };
    }

    private static double Target(Node n) => n.State ? 1 : 0;

    private void Arm(int i)
    {
        var n = _nodes[i];
        n.Due = _step + Math.Max(1, (long)Math.Round(n.Time / StepSeconds));
        _timers.Enqueue(i, n.Due);
    }

    private bool Evaluate(int i)
    {
        var n = _nodes[i];
        if (n.Def is null || n.Def.Moves) return Any(n.In);
        bool input = n.Def.HasInput && Any(n.In), rising = input && !n.PrevIn;
        bool due = n.Due >= 0 && n.Due <= _step;
        n.PrevIn = input;
        switch (n.Def.Kind)
        {
            case MachineKind.And or MachineKind.Or or MachineKind.Xor or MachineKind.Not:
                return Gate(n);
            case MachineKind.Latch:
                return !Any(n.Reset) && (input || n.State);
            case MachineKind.Toggle:
                return rising ? !n.State : n.State;
            case MachineKind.Delay:
                if (input == n.State) { n.Due = -1; return n.State; }
                if (due) { n.Due = -1; return input; }
                if (n.Due < 0) Arm(i);
                return n.State;
            case MachineKind.Pulse:
                if (rising) { Arm(i); return true; }
                if (due) { n.Due = -1; return false; }
                return n.State;
            case MachineKind.Button:
                if (due) { n.Due = -1; return false; }
                return n.State;
            default:
                return n.State; // lever, plate, sensor: set from outside
        }
    }

    private void Set(int i, bool state)
    {
        var n = _nodes[i];
        if (n.State == state) return;
        n.State = state;
        n.Output = state ^ n.Invert;
        Version++;
        if (n.Def?.Stored == true) n.Json["on"] = state; // saved, but not an undo step
        if (n.Def?.Moves == true) _moving.Add(i);
        foreach (int o in n.Out) _dirty.Add(o);
    }
}
