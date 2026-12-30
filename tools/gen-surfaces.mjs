// Writes machines/surfaces.png: the textures of machine parts, furniture and ground, as
// 5 x 4 tiles of 64 px that Godot imports as one texture array. A tile only changes the
// brightness of the colour under it: mid grey (128) leaves it as it is.
// The order is Surfaces.Tile in machines/surfaces.gd.
// Run: node tools/gen-surfaces.mjs, then import the project.
import { writeFileSync } from 'node:fs';
import { deflateSync } from 'node:zlib';

const N = 64, COLS = 5, ROWS = 4;
let seed = 7;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const wrap = v => ((v % N) + N) % N;
const tile = f => Float64Array.from({ length: N * N }, (_, i) => f(i % N, (i / N) | 0));

// Smooth noise that repeats every tile, with `cx` by `cy` bumps.
function noise(cx, cy) {
  const grid = Array.from({ length: cx * cy }, rnd);
  const at = (x, y) => grid[(x % cx) + (y % cy) * cx];
  const ease = t => t * t * (3 - 2 * t);
  return (x, y) => {
    const u = wrap(x) / N * cx, v = wrap(y) / N * cy, i = u | 0, j = v | 0, s = ease(u - i), t = ease(v - j);
    return (at(i, j) * (1 - s) + at(i + 1, j) * s) * (1 - t) + (at(i, j + 1) * (1 - s) + at(i + 1, j + 1) * s) * t - 0.5;
  };
}
const dots = (t, n, f) => { for (let i = 0; i < n; i++) f(t, (rnd() * N) | 0, (rnd() * N) | 0); };
const add = (t, x, y, v) => { t[wrap(x) + wrap(y) * N] += v; };

// ---------- materials: the grain runs along v (down the tile) ----------
function wood() {
  const streak = noise(32, 3), wide = noise(8, 2), bend = noise(2, 4);
  const t = tile((x, y) => {
    const u = x + bend(x, y) * 5;
    return 128 + streak(u, y) * 75 + wide(u, y) * 40 + (rnd() - 0.5) * 10;
  });
  dots(t, 14, (m, x, y) => { const l = 6 + rnd() * 14; for (let i = 0; i < l; i++) add(m, x, y + i, -38); });
  dots(t, 2, (m, x, y) => {  // knots
    for (let j = -5; j <= 5; j++) for (let i = -3; i <= 3; i++) {
      const d = Math.hypot(i / 3, j / 5);
      if (d <= 1) add(m, x + i, y + j, d < 0.45 ? -45 : d > 0.75 ? -28 : 8);
    }
  });
  return t;
}
function metal() {
  const cloud = noise(5, 5), brush = noise(48, 4);
  const t = tile((x, y) => 130 + cloud(x, y) * 38 + brush(x, y) * 26 + (rnd() - 0.5) * 8);
  dots(t, 16, (m, x, y) => { const l = 3 + rnd() * 8, s = rnd() < 0.5 ? 1 : -1; for (let i = 0; i < l; i++) { add(m, x + i * s, y + (i >> 1), 30); add(m, x + i * s, y + (i >> 1) + 1, -16); } });
  dots(t, 22, (m, x, y) => { add(m, x, y, -40); add(m, x + 1, y, -24); add(m, x, y + 1, 18); });
  return t;
}
function stone() {
  const big = noise(6, 6), mid = noise(14, 14);
  const t = tile((x, y) => 128 + Math.round((big(x, y) * 60 + mid(x, y) * 50) / 9) * 9 + (rnd() - 0.5) * 22);
  dots(t, 5, (m, x, y) => {  // cracks
    let a = x, b = y;
    for (let i = 0; i < 16; i++) { add(m, a, b, -48); add(m, a, b + 1, 20); a += rnd() < 0.75 ? 1 : 0; b += rnd() < 0.5 ? 1 : rnd() < 0.3 ? -1 : 0; }
  });
  dots(t, 26, (m, x, y) => { add(m, x, y, -34); add(m, x + 1, y, -34); add(m, x, y + 1, 18); });
  return t;
}
function cloth() {
  const fold = noise(4, 3);
  return tile((x, y) => 128 + ((x >> 1) + (y >> 1) & 1 ? 13 : -13) + (x % 2 ? 5 : -5) + fold(x, y) * 40 + (rnd() - 0.5) * 14);
}
function rope() {
  return tile((x, y) => { const k = (x + y) % 8; return (k < 2 ? 80 : k < 5 ? 146 : 124) + (rnd() - 0.5) * 24; });
}
function leaf() {
  const blot = noise(10, 10);
  return tile((x, y) => { const k = (y + Math.abs(x % 16 - 8)) % 8; return 128 + (k === 0 ? 34 : k === 1 ? -22 : 0) + (x % 16 === 8 ? 28 : 0) + blot(x, y) * 50 + (rnd() - 0.5) * 12; });
}
function grit() {  // glass, clay, rubber, wax: hardly anything
  const cloud = noise(6, 6);
  return tile((x, y) => 128 + cloud(x, y) * 30 + (rnd() - 0.5) * 12);
}
function leather() {
  const cloud = noise(5, 5), fine = noise(20, 20);
  const t = tile((x, y) => 128 + cloud(x, y) * 34 + (Math.abs(fine(x, y)) < 0.05 ? -30 : 6) + (rnd() - 0.5) * 10);
  return t;
}
function tread() {  // raised studs, for what one steps on
  const base = metal();
  return base.map((v, i) => {
    const x = i % N, y = (i / N) | 0, cx = x % 16 - 8, cy = y % 16 - 8, flip = ((x >> 4) + (y >> 4)) & 1;
    const p = flip ? cx + cy : cx - cy, q = flip ? cx - cy : cx + cy;
    return v * 0.92 + 8 + (Math.abs(p) <= 2 && Math.abs(q) <= 9 ? (p < 0 ? 46 : 6) : Math.abs(p) <= 4 && p > 0 && Math.abs(q) <= 9 ? -44 : 0);
  });
}

// ---------- symbols: engraved plates, seen upright ----------
// ink: distance to the drawing in tile units, negative inside. Lines are lit from above.
function plate(ink) {
  const back = metal(), wide = 1.7;
  const d = (x, y) => Math.abs(ink(x + 0.5 - N / 2, N / 2 - y - 0.5)) - wide;
  return tile((x, y) => {
    const e = Math.min(x, y, N - 1 - x, N - 1 - y);
    if (e < 2) return x < 2 || y < 2 ? 175 : 62;
    let v = (back[x + y * N] - 128) * 0.45 + 74;
    if (d(x, y) <= 0) v = 236; else if (d(x, y - 2) <= 0) v = 34;
    return v;
  });
}
const { hypot, abs, min, max } = Math;
const seg = (ax, ay, bx, by) => (x, y) => {
  const dx = bx - ax, dy = by - ay, t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy || 1)));
  return hypot(x - ax - dx * t, y - ay - dy * t);
};
const path = (...p) => any(...p.slice(1).map((q, i) => seg(...p[i], ...q)));
const any = (...f) => (x, y) => min(...f.map(g => abs(g(x, y))));
const curve = f => path(...Array.from({ length: 13 }, (_, i) => f(i / 12)));
const circle = (cx, cy, r) => (x, y) => hypot(x - cx, y - cy) - r;
const disc = (cx, cy, r) => (x, y) => max(0, hypot(x - cx, y - cy) - r);
const arc = (cx, cy, r, a, b) => curve(t => [cx + r * Math.cos(a + (b - a) * t), cy + r * Math.sin(a + (b - a) * t)]);
const { PI } = Math;
const wires = any(seg(-26, 7, -14, 7), seg(-26, -7, -14, -7), seg(17, 0, 26, 0));
const orBody = any(curve(t => [-15 + 34 * t, 15 * Math.sqrt(1 - t * t * 0.999)]), curve(t => [-15 + 34 * t, -15 * Math.sqrt(1 - t * t * 0.999)]),
  curve(t => [-15 + 7 * Math.sin(PI * t), 15 - 30 * t]));
const SYMBOLS = {
  and: any(wires, path([0, 15], [-14, 15], [-14, -15], [0, -15]), arc(0, 0, 15, -PI / 2, PI / 2)),
  or: any(wires, orBody),
  xor: any(wires, orBody, curve(t => [-21 + 7 * Math.sin(PI * t), 15 - 30 * t])),
  not: any(seg(-26, 0, -14, 0), path([-14, 15], [-14, -15], [11, 0], [-14, 15]), circle(15.5, 0, 4), seg(20, 0, 26, 0)),
  latch: any(path([-15, -3], [15, -3], [15, -20], [-15, -20], [-15, -3]), arc(0, 5, 9, 0, PI), seg(-9, 5, -9, -3), disc(0, -11, 2)),
  toggle: any(arc(-9, 0, 11, PI / 2, PI * 1.5), arc(9, 0, 11, -PI / 2, PI / 2), seg(-9, 11, 9, 11), seg(-9, -11, 9, -11), disc(9, 0, 5)),
  delay: any(circle(0, 0, 19), path([0, 12], [0, 0], [9, -5])),
  pulse: path([-24, -10], [-9, -10], [-9, 13], [8, 13], [8, -10], [24, -10]),
  night: any(arc(0, 0, 18, PI * 0.35, PI * 1.65), arc(11, 0, 16.4, PI * 0.57, PI * 1.43)),
  bolt: path([6, 22], [-10, -1], [0, -1], [-6, -22], [11, 4], [1, 4], [6, 22]),
};

const flat = () => tile(() => 128);
const tiles = [flat(), wood(), metal(), stone(), cloth(), rope(), leaf(), grit(), leather(), tread(),
  ...Object.values(SYMBOLS).map(plate)];
if (tiles.length !== COLS * ROWS) throw new Error(`${tiles.length} tiles`);

// Every material keeps the brightness of the colour it lies on: its mean is mid grey.
for (const t of tiles.slice(1, 10)) {
  const mean = t.reduce((a, b) => a + b) / t.length;
  t.forEach((v, i) => { t[i] = v * 128 / mean; });
}
const raw = Buffer.alloc((N * COLS + 1) * N * ROWS);
tiles.forEach((t, k) => t.forEach((v, i) => {
  const x = (k % COLS) * N + i % N, y = ((k / COLS) | 0) * N + ((i / N) | 0);
  raw[y * (N * COLS + 1) + 1 + x] = max(0, min(255, Math.round(v / 4) * 4));  // fewer greys, smaller file
}));
const crc = b => { let c = ~0; for (const v of b) { c ^= v; for (let k = 0; k < 8; k++) c = c >>> 1 ^ (c & 1 ? 0xedb88320 : 0); } return ~c >>> 0; };
const chunk = (type, data) => {
  const body = Buffer.concat([Buffer.from(type), data]), out = Buffer.alloc(body.length + 8);
  out.writeUInt32BE(data.length); body.copy(out, 4); out.writeUInt32BE(crc(body), body.length + 4);
  return out;
};
const head = Buffer.alloc(13);
head.writeUInt32BE(N * COLS); head.writeUInt32BE(N * ROWS, 4); head[8] = 8;  // 8-bit grey
const png = Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head),
  chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
writeFileSync(new URL('../machines/surfaces.png', import.meta.url), png);
console.log('machines/surfaces.png', png.length, 'bytes');
