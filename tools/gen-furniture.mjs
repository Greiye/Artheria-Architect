// Low-poly house furniture + work stations as GLB, same recipe as the web version's
// tavern kit: seeded, vertex colours, flat shading, one material, origin at the floor
// centre, +Z front. Wall pieces sit at the wall face (z = 0) and reach into the room;
// ceiling pieces hang below y = 0. Every face winds outward (checked below), so the
// models draw single-sided.
// Run: node tools/gen-furniture.mjs && node tools/texture-props.mjs && node tools/gen-prop-table.mjs
import { mkdirSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

let seed = 1;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const rr = (a, b) => a + rnd() * (b - a);
const pick = arr => arr[Math.floor(rnd() * arr.length)];
const col = hex => [1, 3, 5].map(i => Math.pow(parseInt(hex.slice(i, i + 2), 16) / 255, 2.2));
const shade = (hex, f) => col(hex).map(v => Math.min(1, v * f));
const { PI, sin, cos } = Math;

const WOOD = ['#8f673d', '#85603a', '#996f43'], DARK = ['#5f4229', '#563b25', '#68492e'];
const STONE = ['#8d8f88', '#7f817b', '#9a9c94'], IRON = ['#4a4f57', '#42474e', '#535962'];
const BRASS = ['#c79a45', '#b98c3b'], LINEN = ['#ece4d2', '#e3dac6'], LEAF = ['#4a8a42', '#3d7a3a', '#5b9a4c'];
const FIRE = ['#ff8a2a', '#ffb13d', '#ffd257'], CLAY = ['#a5623f', '#995838'], WAX = '#efe6cf';
const SPINES = ['#8a3030', '#2f5f8a', '#c39a45', '#3f7a45', '#6b4380', '#b0603a'];

const sub = (a, b) => a.map((v, i) => v - b[i]);
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a, b) => a.reduce((s, v, i) => s + v * b[i], 0);
const norm = a => { const l = Math.hypot(...a) || 1; return a.map(v => v / l); };

class Mesh {
  constructor() { this.pos = []; this.nor = []; this.col = []; this.idx = []; }
  // Flat polygon of a convex part whose inside point is c: winds itself outward.
  face(pts, color, c) {
    let n = norm(cross(sub(pts[1], pts[0]), sub(pts[2], pts[0])));
    if (dot(n, sub(pts[0], c)) < 0) { pts = [...pts].reverse(); n = n.map(v => -v); }
    const base = this.pos.length / 3;
    for (const p of pts) { this.pos.push(...p); this.nor.push(...n); this.col.push(...color); }
    for (let i = 1; i < pts.length - 1; i++) this.idx.push(base, base + i, base + i + 1);
  }
  get tris() { return this.idx.length / 3; }
}

const rotate = ([x, y, z], [rx, ry, rz]) => {
  [x, y] = [x * cos(rz) - y * sin(rz), x * sin(rz) + y * cos(rz)];
  [y, z] = [y * cos(rx) - z * sin(rx), y * sin(rx) + z * cos(rx)];
  return [x * cos(ry) + z * sin(ry), y, -x * sin(ry) + z * cos(ry)];
};
// Box by size and centre, optionally tapered at the top and rotated about its centre.
function box(m, w, h, d, x, y, z, hex, { rot = [0, 0, 0], taper = 1 } = {}) {
  const f = rr(0.94, 1.06), c = [x, y, z];
  const p = (sx, sy, sz) => {
    const t = sy > 0 ? taper : 1;
    return rotate([sx * w / 2 * t, sy * h / 2, sz * d / 2 * t], rot).map((v, i) => v + c[i]);
  };
  m.face([p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1)], shade(hex, 1.08 * f), c);
  m.face([p(-1, -1, 1), p(1, -1, 1), p(1, -1, -1), p(-1, -1, -1)], shade(hex, 0.6 * f), c);
  m.face([p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1)], shade(hex, 0.98 * f), c);
  m.face([p(-1, -1, -1), p(1, -1, -1), p(1, 1, -1), p(-1, 1, -1)], shade(hex, 0.8 * f), c);
  m.face([p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1)], shade(hex, 0.9 * f), c);
  m.face([p(-1, -1, 1), p(-1, -1, -1), p(-1, 1, -1), p(-1, 1, 1)], shade(hex, 0.87 * f), c);
}
// Tapered cylinder between two points. hex: colour or palette, one pick per side.
function rod(m, a, b, r0, r1, hex, segs = 8) {
  const up = norm(sub(b, a)), ref = Math.abs(up[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
  const u = norm(cross(up, ref)), v = cross(up, u), mid = a.map((q, i) => (q + b[i]) / 2);
  const tone = () => shade(Array.isArray(hex) ? pick(hex) : hex, rr(0.9, 1.06));
  const pt = (o, r, i) => { const t = i / segs * 2 * PI; return o.map((q, k) => q + (u[k] * cos(t) + v[k] * sin(t)) * r); };
  const ring = (o, r) => Array.from({ length: segs }, (_, i) => pt(o, r, i));
  for (let i = 0; i < segs; i++) {
    const j = (i + 1) % segs;
    if (r1 < 1e-4) m.face([pt(a, r0, i), pt(a, r0, j), b], tone(), mid);
    else m.face([pt(a, r0, i), pt(a, r0, j), pt(b, r1, j), pt(b, r1, i)], tone(), mid);
  }
  m.face(ring(a, r0), shade(Array.isArray(hex) ? hex[0] : hex, 0.65), mid);
  if (r1 >= 1e-4) m.face(ring(b, r1), shade(Array.isArray(hex) ? hex[0] : hex, 1.08), mid);
}
const post = (m, x, z, y0, y1, r0, r1, hex, segs) => rod(m, [x, y0, z], [x, y1, z], r0, r1, hex, segs);
const legs = (m, w, d, h, t, y = 0) => {
  for (const sx of [-1, 1]) for (const sz of [-1, 1])
    box(m, t, h, t, sx * (w / 2 - t / 2), y + h / 2, sz * (d / 2 - t / 2), pick(DARK));
};
// Planks side by side along x, filling w.
const planks = (m, n, w, h, d, y, z = 0, pal = WOOD) => {
  for (let i = 0; i < n; i++) box(m, w / n - 0.012, h, d, -w / 2 + (i + 0.5) * w / n, y, z, pick(pal));
};
const books = (m, x0, x1, y, z, d, maxH) => {
  for (let x = x0; x < x1 - 0.05;) {
    const w = rr(0.045, 0.08), h = maxH * rr(0.72, 1);
    if (rnd() < 0.88) box(m, w - 0.006, h, d * rr(0.8, 1), x + w / 2, y + h / 2, z, pick(SPINES));
    x += w;
  }
};
const leaves = (m, cx, cy, cz, n, len, spread) => {
  for (let i = 0; i < n; i++) {
    const a = i / n * 2 * PI + rr(-0.2, 0.2), s = spread * rr(0.7, 1.1), h = len * rr(0.75, 1.05);
    const mid = [cx + cos(a) * s * 0.55, cy + h * 0.75, cz + sin(a) * s * 0.55];
    rod(m, [cx, cy, cz], mid, 0.02, 0.045, LEAF, 4);
    rod(m, mid, [cx + cos(a) * s, cy + h, cz + sin(a) * s], 0.045, 0, LEAF, 4);
  }
};
const bottle = (m, x, y, z, hex, s = 1) => {
  post(m, x, z, y, y + 0.11 * s, 0.04 * s, 0.04 * s, hex, 6);
  post(m, x, z, y + 0.11 * s, y + 0.18 * s, 0.03 * s, 0.015 * s, hex, 6);
};

const MODELS = {
  table(m) {
    planks(m, 4, 0.98, 0.06, 0.98, 0.75);
    for (const z of [-0.4, 0.4]) box(m, 0.8, 0.08, 0.04, 0, 0.68, z, pick(DARK));
    for (const x of [-0.4, 0.4]) box(m, 0.04, 0.08, 0.8, x, 0.68, 0, pick(DARK));
    legs(m, 0.88, 0.88, 0.72, 0.09);
  },
  chair(m) {
    planks(m, 3, 0.42, 0.05, 0.42, 0.45);
    for (const x of [-0.18, 0.18]) {
      box(m, 0.05, 0.43, 0.05, x, 0.215, 0.18, pick(DARK));
      box(m, 0.05, 0.95, 0.05, x, 0.475, -0.18, pick(DARK));
    }
    for (const y of [0.62, 0.75, 0.88]) box(m, 0.32, 0.08, 0.025, 0, y, -0.18, pick(WOOD));
    box(m, 0.31, 0.03, 0.03, 0, 0.2, 0.18, pick(DARK));
  },
  bed(m) {
    for (const [z, h] of [[-0.95, 0.95], [0.95, 0.6]]) {
      for (const x of [-0.45, 0.45]) box(m, 0.09, h, 0.09, x, h / 2, z, pick(DARK));
      planks(m, 4, 0.82, h - 0.3, 0.05, 0.2 + (h - 0.3) / 2, z);
    }
    for (const x of [-0.46, 0.46]) box(m, 0.06, 0.16, 1.82, x, 0.28, 0, pick(WOOD));
    box(m, 0.86, 0.18, 1.8, 0, 0.35, 0, LINEN[1]);
    box(m, 0.9, 0.09, 1.2, 0, 0.45, 0.28, '#3f7f7a');
    box(m, 0.9, 0.1, 0.18, 0, 0.455, -0.38, LINEN[0]);
    box(m, 0.56, 0.12, 0.3, 0, 0.49, -0.68, LINEN[0], { taper: 0.85 });
  },
  chest(m) {
    box(m, 0.92, 0.32, 0.44, 0, 0.16, 0, WOOD[0]);
    box(m, 0.94, 0.1, 0.46, 0, 0.36, 0, DARK[0]);
    box(m, 0.92, 0.09, 0.44, 0, 0.455, 0, WOOD[1], { taper: 0.86 });
    for (const x of [-0.32, 0.32]) box(m, 0.06, 0.42, 0.475, x, 0.21, 0, pick(IRON));
    box(m, 0.12, 0.14, 0.03, 0, 0.34, 0.235, BRASS[0]);
  },
  barrel(m) {
    post(m, 0, 0, 0, 0.45, 0.18, 0.225, WOOD, 10);
    post(m, 0, 0, 0.45, 0.87, 0.225, 0.18, WOOD, 10);
    for (const [y, r] of [[0.12, 0.205], [0.33, 0.228], [0.54, 0.228], [0.73, 0.21]]) post(m, 0, 0, y, y + 0.05, r, r, IRON[0], 10);
    post(m, 0, 0, 0.87, 0.9, 0.16, 0.16, DARK, 10);
  },
  bookshelf(m) {
    box(m, 0.94, 1.86, 0.03, 0, 0.93, -0.22, DARK[1]);
    for (const x of [-0.47, 0.47]) box(m, 0.05, 1.86, 0.46, x, 0.93, 0, pick(WOOD));
    box(m, 1, 0.05, 0.5, 0, 1.875, 0, DARK[0]);
    for (let s = 0; s < 5; s++) {
      const y = 0.08 + s * 0.36;
      box(m, 0.9, 0.035, 0.42, 0, y, 0.01, pick(WOOD));
      books(m, -0.43, s % 2 ? 0.2 : 0.43, y + 0.018, 0.04, 0.28, 0.28);
      if (s % 2) bottle(m, 0.32, y + 0.018, 0.06, '#6f8f86', 1.1);
    }
  },
  rug(m) {
    box(m, 1.9, 0.012, 1.4, 0, 0.006, 0, '#8e3b3b');
    box(m, 1.66, 0.014, 1.16, 0, 0.008, 0, '#c9a14a');
    box(m, 1.54, 0.016, 1.04, 0, 0.009, 0, '#7f3234');
    box(m, 0.52, 0.018, 0.52, 0, 0.01, 0, '#c9a14a', { rot: [0, PI / 4, 0] });
    box(m, 0.34, 0.02, 0.34, 0, 0.011, 0, '#2f5f6a', { rot: [0, PI / 4, 0] });
    for (const x of [-0.96, 0.96]) for (let i = 0; i < 12; i++) box(m, 0.05, 0.006, 0.05, x, 0.004, -0.62 + i * 0.113, LINEN[1]);
  },
  hearth(m) {
    box(m, 1, 0.12, 1, 0, 0.06, 0, STONE[1]);
    for (const x of [-0.39, 0.39]) for (let i = 0; i < 3; i++) box(m, 0.21, 0.22, 0.72, x, 0.23 + i * 0.225, -0.13, pick(STONE));
    box(m, 0.58, 0.68, 0.14, 0, 0.46, -0.42, '#34302d');
    box(m, 1, 0.14, 0.82, 0, 0.86, -0.09, STONE[2]);
    box(m, 1, 0.07, 0.9, 0, 0.965, -0.05, DARK[0]);
    for (const [z, a] of [[-0.1, 0.2], [0.05, -0.25], [-0.02, 0.9]]) rod(m, [-0.2 * cos(a), 0.18, z - 0.2 * sin(a)], [0.2 * cos(a), 0.2, z + 0.2 * sin(a)], 0.05, 0.045, DARK, 6);
    for (let i = 0; i < 5; i++) box(m, 0.05, 0.03, 0.05, rr(-0.18, 0.18), 0.14, rr(-0.15, 0.12), pick(FIRE));
  },
  stove(m) {
    legs(m, 0.9, 0.86, 0.14, 0.09);
    box(m, 0.92, 0.6, 0.86, 0, 0.44, -0.02, IRON[0]);
    box(m, 1, 0.06, 0.96, 0, 0.77, 0, IRON[2]);
    box(m, 0.4, 0.3, 0.03, -0.16, 0.42, 0.42, IRON[1]);
    box(m, 0.26, 0.12, 0.035, -0.16, 0.42, 0.425, FIRE[0]);
    box(m, 0.2, 0.3, 0.03, 0.27, 0.42, 0.42, IRON[2]);
    for (const x of [0.02, 0.2]) box(m, 0.02, 0.1, 0.04, x, 0.42, 0.445, BRASS[0]);
    for (const x of [-0.24, 0.24]) post(m, x, 0.16, 0.8, 0.815, 0.16, 0.16, IRON[1], 10);
    post(m, -0.24, 0.16, 0.815, 0.97, 0.13, 0.14, ['#9a6240', '#a86c48'], 10);
    post(m, -0.24, 0.16, 0.97, 0.99, 0.145, 0.1, '#8a5638', 10);
    post(m, 0.24, -0.3, 0.8, 1.0, 0.08, 0.08, IRON, 8);
  },
  storageShelf(m) {
    for (const x of [-0.46, 0.46]) for (const z of [-0.2, 0.2]) box(m, 0.06, 1.9, 0.06, x, 0.95, z, pick(DARK));
    for (let s = 0; s < 4; s++) box(m, 0.96, 0.04, 0.46, 0, 0.14 + s * 0.52, 0, pick(WOOD));
    box(m, 0.36, 0.3, 0.34, -0.22, 0.31, 0, WOOD[1]); box(m, 0.38, 0.05, 0.36, -0.22, 0.42, 0, DARK[0]);
    post(m, 0.22, 0, 0.16, 0.5, 0.14, 0.15, CLAY, 9);
    for (const x of [-0.28, -0.02]) { post(m, x, 0, 0.68, 0.88, 0.09, 0.11, LINEN, 7); post(m, x, 0, 0.88, 0.96, 0.05, 0.07, LINEN[1], 7); }
    box(m, 0.26, 0.2, 0.3, 0.28, 0.78, 0, WOOD[2]);
    for (let i = 0; i < 5; i++) bottle(m, -0.34 + i * 0.16, 1.2, rr(-0.06, 0.08), pick(['#6f8f86', '#9a6240', '#7a8a4a', '#8a4a4a']), rr(1.1, 1.5));
    rod(m, [-0.3, 1.8, 0], [0.05, 1.8, 0], 0.08, 0.08, ['#c2aa76', '#b49a68'], 8);
    box(m, 0.28, 0.1, 0.28, 0.26, 1.77, 0, LINEN[1]);
  },
  workbench(m) {
    planks(m, 5, 1.46, 0.08, 0.92, 0.86);
    legs(m, 1.36, 0.82, 0.82, 0.11);
    planks(m, 3, 1.2, 0.04, 0.7, 0.24, 0, DARK);
    box(m, 0.18, 0.06, 0.16, 0.56, 0.93, 0.32, IRON[0]); box(m, 0.06, 0.12, 0.16, 0.5, 0.99, 0.32, IRON[2]); box(m, 0.06, 0.12, 0.16, 0.62, 0.99, 0.32, IRON[2]);
    rod(m, [-0.5, 0.925, 0.1], [-0.2, 0.925, 0.24], 0.018, 0.018, WOOD, 6); box(m, 0.07, 0.07, 0.16, -0.2, 0.935, 0.24, IRON[0], { rot: [0, 0.43, 0] });
    box(m, 0.5, 0.05, 0.12, -0.1, 0.925, -0.24, WOOD[2], { rot: [0, 0.12, 0] });
    box(m, 0.36, 0.22, 0.3, -0.3, 0.37, 0, DARK[2]);
  },
  fern(m) {
    post(m, 0, 0, 0, 0.28, 0.12, 0.17, CLAY, 9); post(m, 0, 0, 0.28, 0.33, 0.185, 0.185, CLAY[0], 9);
    post(m, 0, 0, 0.33, 0.335, 0.15, 0.15, '#4a3626', 9);
    leaves(m, 0, 0.32, 0, 9, 0.42, 0.24); leaves(m, 0, 0.32, 0, 5, 0.58, 0.12);
  },
  torch(m) { // wall: head at about y +0.2
    box(m, 0.1, 0.2, 0.03, 0, -0.06, 0.015, IRON[1]);
    rod(m, [0, -0.04, 0.02], [0, 0.0, 0.13], 0.018, 0.018, IRON[2], 6);
    rod(m, [0, -0.2, 0.09], [0, 0.14, 0.2], 0.022, 0.032, DARK, 7);
    rod(m, [0, 0.1, 0.187], [0, 0.19, 0.216], 0.035, 0.06, IRON, 8);
    rod(m, [0, 0.19, 0.216], [0, 0.23, 0.228], 0.045, 0.02, FIRE, 7);
  },
  banner(m) {
    rod(m, [-0.24, 0.2, 0.06], [0.24, 0.2, 0.06], 0.02, 0.02, DARK, 6);
    for (const x of [-0.24, 0.24]) { rod(m, [x, 0.2, 0.06], [x + Math.sign(x) * 0.01, 0.2, 0.06], 0.035, 0.035, BRASS, 6); box(m, 0.03, 0.03, 0.07, x * 0.8, 0.2, 0.035, IRON[0]); }
    box(m, 0.42, 1.0, 0.016, 0, -0.32, 0.06, '#8a2f3a');
    for (const x of [-0.19, 0.19]) box(m, 0.03, 1.0, 0.022, x, -0.32, 0.06, BRASS[0]);
    for (const x of [-0.14, 0, 0.14]) box(m, 0.14, 0.12, 0.016, x, -0.86, 0.06, x ? '#8a2f3a' : BRASS[0], { rot: [0, 0, PI / 4], taper: 1 });
    box(m, 0.2, 0.2, 0.026, 0, -0.22, 0.06, BRASS[0], { rot: [0, 0, PI / 4] });
    box(m, 0.1, 0.1, 0.034, 0, -0.22, 0.06, '#8a2f3a', { rot: [0, 0, PI / 4] });
  },
  painting(m) {
    box(m, 0.48, 0.38, 0.02, 0, 0, 0.012, '#7fa9c4');
    box(m, 0.44, 0.13, 0.006, 0, -0.11, 0.024, '#4f7a3a');
    box(m, 0.16, 0.16, 0.004, -0.1, -0.02, 0.023, '#5f7f8a', { rot: [0, 0, PI / 4] });
    box(m, 0.05, 0.05, 0.005, 0.13, 0.1, 0.024, '#f2d98a');
    for (const y of [-0.2, 0.2]) box(m, 0.5, 0.05, 0.045, 0, y, 0.023, BRASS[0]);
    for (const x of [-0.24, 0.24]) box(m, 0.05, 0.36, 0.045, x, 0, 0.023, BRASS[1]);
  },
  wallshelf(m) {
    box(m, 0.48, 0.035, 0.22, 0, 0.018, 0.11, WOOD[0]);
    for (const x of [-0.17, 0.17]) { box(m, 0.03, 0.14, 0.03, x, -0.07, 0.015, IRON[0]); rod(m, [x, -0.12, 0.02], [x, 0, 0.18], 0.012, 0.012, IRON, 5); }
  },
  lantern(m) { // ceiling: hangs below y = 0
    for (let i = 0; i < 4; i++) box(m, i % 2 ? 0.012 : 0.034, 0.06, i % 2 ? 0.034 : 0.012, 0, -0.03 - i * 0.05, 0, IRON[0]);
    rod(m, [0, -0.26, 0], [0, -0.18, 0], 0.12, 0.02, IRON, 4);
    post(m, 0, 0, -0.48, -0.41, 0.03, 0.026, WAX, 7);
    for (const x of [-0.075, 0.075]) for (const z of [-0.075, 0.075]) box(m, 0.02, 0.24, 0.02, x, -0.38, z, IRON[1]);
    box(m, 0.19, 0.03, 0.19, 0, -0.265, 0, IRON[2]); box(m, 0.19, 0.04, 0.19, 0, -0.5, 0, IRON[2]);
  },
  chandelier(m) {
    rod(m, [0, -0.42, 0], [0, 0, 0], 0.015, 0.015, IRON, 6);
    post(m, 0, 0, -0.56, -0.42, 0.05, 0.07, IRON, 8);
    for (let i = 0; i < 8; i++) {
      const a = i / 8 * 2 * PI, b = (i + 1) / 8 * 2 * PI, R = 0.4;
      rod(m, [cos(a) * R, -0.5, sin(a) * R], [cos(b) * R, -0.5, sin(b) * R], 0.028, 0.028, DARK, 5);
      if (i % 2) { rod(m, [cos(a) * R, -0.49, sin(a) * R], [0, -0.12, 0], 0.01, 0.01, IRON, 4); continue; }
      post(m, cos(a) * R, sin(a) * R, -0.48, -0.45, 0.05, 0.05, BRASS, 7);
      post(m, cos(a) * R, sin(a) * R, -0.45, -0.34, 0.025, 0.022, WAX, 6);
      post(m, cos(a) * R, sin(a) * R, -0.34, -0.27, 0.02, 0, FIRE, 5);
    }
  },
  candle(m) {
    post(m, 0, 0, 0, 0.02, 0.06, 0.055, BRASS, 8);
    post(m, 0, 0, 0.02, 0.15, 0.032, 0.028, WAX, 8);
    post(m, 0, 0, 0.15, 0.2, 0.012, 0, FIRE, 5);
  },
  mug(m) {
    post(m, 0, 0, 0, 0.12, 0.045, 0.05, WOOD, 8);
    for (const y of [0.02, 0.09]) post(m, 0, 0, y, y + 0.015, 0.052, 0.052, IRON[0], 8);
    box(m, 0.03, 0.015, 0.02, 0.065, 0.095, 0, DARK[0]); box(m, 0.03, 0.015, 0.02, 0.065, 0.035, 0, DARK[0]); box(m, 0.015, 0.075, 0.02, 0.08, 0.065, 0, DARK[0]);
  },
  books(m) {
    box(m, 0.22, 0.045, 0.16, 0, 0.0225, 0, SPINES[0]);
    box(m, 0.2, 0.04, 0.145, 0.008, 0.065, 0.004, SPINES[1], { rot: [0, 0.2, 0] });
    box(m, 0.18, 0.045, 0.13, -0.008, 0.1075, 0, SPINES[2], { rot: [0, -0.15, 0] });
  },
  pot(m) {
    post(m, 0, 0, 0, 0.1, 0.055, 0.075, CLAY, 8); post(m, 0, 0, 0.1, 0.12, 0.085, 0.085, CLAY[0], 8);
    leaves(m, 0, 0.11, 0, 7, 0.17, 0.09);
  },
  // Blacksmith: forge with bellows hood at the back, anvil on its stump in front.
  forge(m) {
    for (let i = 0; i < 3; i++) for (const y of [0.14, 0.42]) box(m, 0.44, 0.27, 0.82, -0.66 + i * 0.45, y, -0.32, pick(STONE));
    box(m, 1.4, 0.08, 0.88, -0.21, 0.6, -0.32, STONE[2]);
    box(m, 0.92, 0.05, 0.56, -0.21, 0.66, -0.32, '#2e2b2a');
    for (let i = 0; i < 16; i++) box(m, 0.09, 0.07, 0.09, -0.21 + rr(-0.38, 0.38), 0.7, -0.32 + rr(-0.2, 0.2), i % 3 ? '#3a3533' : pick(FIRE), { rot: [rr(0, 1), rr(0, 3), 0] });
    for (const x of [-0.84, 0.42]) box(m, 0.12, 0.9, 0.16, x, 1.08, -0.66, pick(STONE));
    box(m, 1.4, 0.5, 0.86, -0.21, 1.76, -0.32, STONE[1], { taper: 0.5 });
    box(m, 0.5, 0.24, 0.34, -0.21, 2.1, -0.32, STONE[0]);
    rod(m, [0.52, 0.72, -0.6], [0.52, 0.72, -0.12], 0.1, 0.2, ['#7a4a30', '#6b4029'], 8); // bellows
    box(m, 0.32, 0.06, 0.6, 0.62, 0.5, -0.34, DARK[0]); legs(m, 0.3, 0.5, 0.48, 0.06);
    post(m, 0.58, 0.5, 0, 0.42, 0.2, 0.17, DARK, 9); // stump
    box(m, 0.2, 0.08, 0.2, 0.58, 0.46, 0.5, IRON[0], { taper: 0.75 }); box(m, 0.12, 0.1, 0.13, 0.58, 0.54, 0.5, IRON[1]);
    box(m, 0.36, 0.12, 0.17, 0.56, 0.65, 0.5, IRON[2]); rod(m, [0.74, 0.66, 0.5], [0.95, 0.68, 0.5], 0.06, 0, IRON, 7);
    rod(m, [0.42, 0.73, 0.52], [0.66, 0.73, 0.44], 0.015, 0.015, WOOD, 6); box(m, 0.07, 0.07, 0.14, 0.66, 0.745, 0.44, IRON[0], { rot: [0, 0.3, 0] });
    post(m, -0.62, 0.5, 0, 0.38, 0.17, 0.2, WOOD, 10); post(m, -0.62, 0.5, 0.1, 0.14, 0.19, 0.195, IRON[0], 10); // quench bucket
    post(m, -0.62, 0.5, 0.38, 0.385, 0.17, 0.17, '#3f7f8a', 10);
  },
  // Doctor: treatment cot with a medicine cabinet at its head.
  doctorTable(m) {
    legs(m, 0.86, 1.5, 0.5, 0.08);
    for (const x of [-0.42, 0.42]) box(m, 0.06, 0.1, 1.56, x, 0.52, 0.18, pick(WOOD));
    box(m, 0.84, 0.05, 1.56, 0, 0.53, 0.18, WOOD[1]);
    box(m, 0.82, 0.1, 1.5, 0, 0.61, 0.18, LINEN[0]);
    box(m, 0.5, 0.09, 0.26, 0, 0.7, -0.38, LINEN[1], { taper: 0.85 });
    box(m, 0.84, 0.03, 0.6, 0, 0.67, 0.58, '#9fc0b4');
    box(m, 1, 1.7, 0.3, 0, 0.85, -0.83, WOOD[0]);
    box(m, 1, 0.05, 0.34, 0, 1.725, -0.82, DARK[0]);
    box(m, 0.86, 0.72, 0.02, 0, 1.28, -0.675, DARK[1]);
    for (const y of [0.95, 1.28]) box(m, 0.86, 0.03, 0.13, 0, y, -0.62, WOOD[2]);
    for (const y of [0.965, 1.295]) for (let i = 0; i < 5; i++) bottle(m, -0.34 + i * 0.17, y, -0.61, pick(['#5f9a8a', '#8a4a4a', '#c9a14a', '#6f7fae', '#d9d4c4']), rr(0.85, 1.25));
    box(m, 0.26, 0.26, 0.012, 0, 1.58, -0.673, LINEN[0]);
    box(m, 0.07, 0.2, 0.02, 0, 1.58, -0.668, '#a83232'); box(m, 0.2, 0.07, 0.021, 0, 1.58, -0.668, '#a83232');
  },
};

function writeGlb(path, mesh, name) {
  const pos = new Float32Array(mesh.pos), nor = new Float32Array(mesh.nor), color = new Float32Array(mesh.col), idx = new Uint16Array(mesh.idx);
  const min = [0, 1, 2].map(k => Math.min(...mesh.pos.filter((_, i) => i % 3 === k))), max = [0, 1, 2].map(k => Math.max(...mesh.pos.filter((_, i) => i % 3 === k)));
  const parts = [pos, nor, color, idx].map(a => Buffer.from(a.buffer)); let off = 0;
  const views = parts.map((b, i) => { const v = { buffer: 0, byteOffset: off, byteLength: b.length, target: i === 3 ? 34963 : 34962 }; off += b.length; return v; });
  const n = pos.length / 3, attr = (i, extra) => ({ bufferView: i, componentType: 5126, count: n, type: 'VEC3', ...extra });
  const gltf = {
    asset: { version: '2.0', generator: 'gen-furniture.mjs' }, scene: 0, scenes: [{ nodes: [0] }], nodes: [{ mesh: 0, name }],
    meshes: [{ name, primitives: [{ attributes: { POSITION: 0, NORMAL: 1, COLOR_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ name, pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: 1 } }],
    accessors: [attr(0, { min, max }), attr(1), attr(2), { bufferView: 3, componentType: 5123, count: idx.length, type: 'SCALAR' }],
    bufferViews: views, buffers: [{ byteLength: off }],
  };
  const pad = (b, fill) => Buffer.concat([b, Buffer.alloc((4 - b.length % 4) % 4, fill)]);
  const chunk = (b, type) => { const h = Buffer.alloc(8); h.writeUInt32LE(b.length, 0); h.write(type, 4, 'latin1'); return Buffer.concat([h, b]); };
  const body = Buffer.concat([chunk(pad(Buffer.from(JSON.stringify(gltf)), 0x20), 'JSON'), chunk(pad(Buffer.concat(parts), 0), 'BIN\0')]);
  const head = Buffer.alloc(12); head.write('glTF', 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(12 + body.length, 8);
  writeFileSync(path, Buffer.concat([head, body]));
}

// Builds every model of a kit into assets/props/<kit>/. Other generators use it too.
function writeKit(kit, models) {
  const out = new URL(`../assets/props/${kit}/`, import.meta.url);
  mkdirSync(out, { recursive: true });
  for (const [name, build] of Object.entries(models)) {
    seed = [...name].reduce((s, c) => (s * 31 + c.charCodeAt(0)) % 2147483647, 7); // stable per model
    const m = new Mesh(); build(m);
    writeGlb(new URL(`${name}.glb`, out), m, name);
    console.log(name.padEnd(16), String(m.tris).padStart(5), 'tris');
  }
}
if (import.meta.url === pathToFileURL(process.argv[1]).href) writeKit('furniture', MODELS);

export {
  rnd, rr, pick, col, shade, sub, cross, dot, norm, Mesh, rotate, box, rod, post, legs, planks, books, leaves, bottle, writeKit,
  WOOD, DARK, STONE, IRON, BRASS, LINEN, LEAF, FIRE, CLAY, WAX, SPINES,
};
