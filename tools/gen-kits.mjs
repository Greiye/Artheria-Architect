// Plants, props and work stations as GLB, in the recipe of gen-furniture.mjs (seeded,
// vertex colours, flat shading, origin at the mount point, +Z front, single-sided).
// Plants are one small mesh each, so a hedge row or a field is one draw call per kind.
// Run: node tools/gen-kits.mjs && node tools/texture-props.mjs && node tools/gen-prop-table.mjs
// node tools/gen-kits.mjs --rows prints the catalog rows for core/builder_catalog.gd.
import {
  rr, pick, shade, rnd, box, rod, post, legs, planks, books, bottle, writeKit,
  WOOD, DARK, STONE, IRON, BRASS, LINEN, LEAF, FIRE, CLAY, WAX, SPINES,
} from './gen-furniture.mjs';

const { PI, sin, cos, ceil, max, abs } = Math;
const DEEP = ['#2f6a35', '#376f38', '#2a5f33'], PALE = ['#7fae5a', '#8fb866', '#74a552'], DRY = ['#c9b25a', '#bfa650', '#d4bd68'];
const BARK = ['#6a4a30', '#5f4229', '#75533a'], BIRCH = ['#e6e2d6', '#d9d5c8'], BONE = ['#e8e0cc', '#ddd4bd'];
const GOLD = ['#e0b040', '#d4a436'], RED = '#a83232', BLUE = '#3f5f9a', PURPLE = '#6b4380', STRAW = ['#c4a85c', '#b89c52', '#ccb268'];
const HIDE = ['#b07a4a', '#a56f42', '#bb8656'], COAL = ['#2e2b2a', '#383432', '#262322'], WATER = '#3f7f8a';

// Four corners as a small solid: grass blades, leaves, petals, gem points.
function tet(m, a, b, c, d, color) {
  const mid = [0, 1, 2].map(k => (a[k] + b[k] + c[k] + d[k]) / 4);
  for (const f of [[a, b, c], [a, b, d], [a, c, d], [b, c, d]]) m.face(f, color, mid);
}
// A leaf or blade from a point on the ground: two base corners, a tip, a spine behind.
function blade(m, x, y, z, h, w, lean, turn, pal, f = 1) {
  const dx = cos(turn), dz = sin(turn), tip = [x + dx * lean, y + h, z + dz * lean];
  tet(m, [x - dz * w, y, z + dx * w], [x + dz * w, y, z - dx * w], tip, [x - dx * w * 0.6 + dx * lean * 0.4, y + h * 0.45, z - dz * w * 0.6 + dz * lean * 0.4],
    shade(pick(pal), rr(0.88, 1.1) * f));
}
// Jittered ball for crowns, bushes and rocks; darker underneath. open: no underside.
function blob(m, [cx, cy, cz], [rx, ry, rz], pal, { stacks = 3, segs = 6, jitter = 0.12, floor = -9, open = false } = {}) {
  const c = [cx, max(cy, floor + 0.01), cz], rows = [];
  for (let s = 1; s < stacks; s++) {
    const lat = -PI / 2 + s / stacks * PI;
    rows.push(Array.from({ length: segs }, (_, i) => {
      const a = (i + (s % 2) * 0.5) / segs * 2 * PI, j = 1 + rr(-jitter, jitter);
      return [cx + cos(lat) * cos(a) * rx * j, max(cy + sin(lat) * ry * j, floor), cz + cos(lat) * sin(a) * rz * j];
    }));
  }
  const bottom = [cx, max(cy - ry, floor), cz], top = [cx, cy + ry * (1 + rr(-jitter, jitter)), cz];
  const tone = s => shade(pick(pal), (0.72 + 0.42 * s / stacks) * rr(0.93, 1.07));
  for (let i = 0; i < segs; i++) {
    const j = (i + 1) % segs;
    if (!open) m.face([bottom, rows[0][i], rows[0][j]], tone(0), c);
    m.face([top, rows.at(-1)[i], rows.at(-1)[j]], tone(stacks), c);
    for (let s = 0; s + 1 < rows.length; s++) {
      const k = (s % 2) ? j : i, l = (s % 2) ? i : j;  // the upper row is half a step on
      m.face([rows[s][i], rows[s][j], rows[s + 1][k]], tone(s + 1), c);
      m.face([rows[s + 1][i], rows[s + 1][j], rows[s][l]], tone(s + 1.5), c);
    }
  }
}
// A shape in z and y drawn out along x (hedges, troughs, roofs). The outline must bulge.
function prism(m, outline, x0, x1, pal, y = 0, z = 0) {
  const at = (x, [pz, py]) => [x, y + py, z + pz], n = outline.length;
  const mid = [(x0 + x1) / 2, y + outline.reduce((s, p) => s + p[1], 0) / n, z + outline.reduce((s, p) => s + p[0], 0) / n];
  const tone = f => shade(Array.isArray(pal) ? pick(pal) : pal, rr(0.92, 1.06) * f);
  for (let i = 0; i < n; i++) {
    const a = outline[i], b = outline[(i + 1) % n], up = (a[1] + b[1]) / 2 > mid[1] - y ? 1.05 : 0.85;
    m.face([at(x0, a), at(x0, b), at(x1, b), at(x1, a)], tone(up), mid);
  }
  m.face(outline.map(p => at(x0, p)), tone(0.82), mid); m.face(outline.map(p => at(x1, p)), tone(0.9), mid);
}
const wheel = (m, x, y, z, r, w, pal = DARK) => { rod(m, [x - w / 2, y, z], [x + w / 2, y, z], r, r, pal, 10); rod(m, [x - w / 2 - 0.01, y, z], [x + w / 2 + 0.01, y, z], r * 0.22, r * 0.22, IRON, 6); };
const bush = (m, x, z, r, h, pal, o = {}) => blob(m, [x, h * 0.42, z], [r, h * 0.6, r], pal, { floor: 0, open: true, stacks: 3, segs: 6, ...o });
const flower = (m, x, z, h, hex, y = 0) => {
  rod(m, [x, y, z], [x + rr(-0.03, 0.03), y + h, z + rr(-0.03, 0.03)], 0.012, 0.008, PALE, 3);
  blob(m, [x, y + h, z], [0.05, 0.035, 0.05], [hex], { stacks: 2, segs: 5, jitter: 0.05 });
  tet(m, [x - 0.02, y + h + 0.02, z - 0.02], [x + 0.02, y + h + 0.02, z - 0.02], [x, y + h + 0.02, z + 0.025], [x, y + h + 0.055, z], shade(GOLD[0], 1));
};
const trunk = (m, h, r, pal = BARK, lean = 0) => rod(m, [0, 0, 0], [lean, h, 0], r, r * 0.55, pal, 6);
const candleAt = (m, x, y, z, h = 0.12) => { post(m, x, z, y, y + h, 0.02, 0.018, WAX, 6); post(m, x, z, y + h, y + h + 0.05, 0.012, 0, FIRE, 4); };
const coin = (m, x, y, z, r = 0.03) => post(m, x, z, y, y + 0.012, r, r, GOLD, 6);
const gem = (m, x, y, z, s, hex) => { post(m, x, z, y, y + s * 0.5, s * 0.35, s * 0.6, hex, 5); post(m, x, z, y + s * 0.5, y + s * 0.85, s * 0.6, s * 0.25, hex, 5); };
const sackAt = (m, x, y, z, s = 1, pal = HIDE) => { blob(m, [x, y + 0.26 * s, z], [0.22 * s, 0.28 * s, 0.2 * s], pal, { floor: y, stacks: 3, segs: 6, jitter: 0.06 }); post(m, x, z, y + 0.5 * s, y + 0.6 * s, 0.05 * s, 0.09 * s, pal, 6); };
const hoop = (m, y, r, n, t, pal, x = 0, z = 0) => { for (let i = 0; i < n; i++) { const a = i / n * 2 * PI, b = (i + 1) / n * 2 * PI; rod(m, [x + cos(a) * r, y, z + sin(a) * r], [x + cos(b) * r, y, z + sin(b) * r], t, t, pal, 4); } };

// n: name in the menu, p: price, x: more catalog fields, rule: floor unless given,
// fp: footprint in half-metre cells when the model's own size is not it, b: the model.
const PLANTS = {
  bushRound: { n: 'Round bush', p: 12, b(m) { bush(m, 0, 0, 0.42, 0.8, LEAF); bush(m, 0.2, 0.14, 0.26, 0.55, DEEP); bush(m, -0.2, -0.12, 0.24, 0.6, PALE); } },
  bushBerry: { n: 'Berry bush', p: 15, b(m) {
    bush(m, 0, 0, 0.4, 0.78, DEEP); bush(m, 0.16, -0.16, 0.26, 0.6, LEAF);
    for (let i = 0; i < 9; i++) { const a = rr(0, 2 * PI), y = rr(0.3, 0.7), r = 0.4 * Math.sqrt(1 - ((y - 0.33) / 0.47) ** 2) * 0.98; box(m, 0.05, 0.05, 0.05, cos(a) * r, y, sin(a) * r, pick(['#c0283a', '#a82035']), { rot: [0.6, a, 0.6] }); }
  } },
  bushFlower: { n: 'Flowering bush', p: 18, b(m) {
    bush(m, 0, 0, 0.42, 0.85, LEAF); bush(m, -0.18, 0.15, 0.26, 0.6, PALE);
    for (let i = 0; i < 10; i++) { const a = rr(0, 2 * PI), y = rr(0.35, 0.8), r = 0.42 * Math.sqrt(max(0.05, 1 - ((y - 0.36) / 0.51) ** 2)); blob(m, [cos(a) * r, y, sin(a) * r], [0.06, 0.05, 0.06], [pick(['#e88aa8', '#f2a6bd', '#f4f0e4'])], { stacks: 2, segs: 5, jitter: 0.05 }); }
  } },
  bushLarge: { n: 'Large bush', p: 22, b(m) { bush(m, 0, 0, 0.62, 1.3, DEEP, { segs: 7 }); bush(m, 0.36, 0.22, 0.36, 0.85, LEAF); bush(m, -0.34, 0.2, 0.34, 0.75, LEAF); bush(m, 0.05, -0.38, 0.32, 0.9, PALE); } },
  hedge: { n: 'Hedge 1 m', p: 14, fp: [2, 1], b(m) { prism(m, [[-0.24, 0], [-0.22, 0.78], [-0.11, 0.98], [0.11, 0.98], [0.22, 0.78], [0.24, 0]], -0.5, 0.5, DEEP); } },
  hedgeLong: { n: 'Hedge 2 m', p: 26, fp: [4, 1], b(m) { for (const x of [-1, 0]) prism(m, [[-0.24, 0], [-0.22, 0.78], [-0.11, 0.98], [0.11, 0.98], [0.22, 0.78], [0.24, 0]], x, x + 1, DEEP); } },
  hedgeCorner: { n: 'Hedge corner', p: 10, fp: [1, 1], b(m) { box(m, 0.5, 0.86, 0.5, 0, 0.43, 0, DEEP[0], { taper: 0.9 }); blob(m, [0, 0.98, 0], [0.24, 0.2, 0.24], LEAF, { stacks: 3, segs: 6 }); } },
  hedgeArch: { n: 'Hedge arch', p: 60, fp: [4, 1], x: 'solids = [box(-1, 0, -0.25, -0.5, 2.6, 0.25), box(0.5, 0, -0.25, 1, 2.6, 0.25)]', b(m) {
    for (const s of [-1, 1]) { box(m, 0.5, 2.1, 0.48, s * 0.75, 1.05, 0, pick(DEEP)); box(m, 0.5, 0.3, 0.46, s * 0.42, 2.12, 0, pick(LEAF), { rot: [0, 0, -s * 0.7] }); }
    box(m, 1.1, 0.4, 0.48, 0, 2.38, 0, DEEP[1], { taper: 0.82 });
  } },
  flowers: { n: 'Flowers', p: 6, x: 'flat = true', b(m) { for (let i = 0; i < 6; i++) flower(m, rr(-0.17, 0.17), rr(-0.17, 0.17), rr(0.2, 0.36), pick(['#d8483e', '#e8c23c', '#f4f0e4', '#7a6ad0'])); for (let i = 0; i < 5; i++) blade(m, rr(-0.18, 0.18), 0, rr(-0.18, 0.18), rr(0.1, 0.18), 0.03, rr(0, 0.06), rr(0, 6), PALE); } },
  flowerBed: { n: 'Flower bed', p: 20, x: 'flat = true', b(m) {
    box(m, 0.96, 0.05, 0.96, 0, 0.025, 0, '#4a3626');
    for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) flower(m, -0.36 + i * 0.24 + rr(-0.04, 0.04), -0.36 + j * 0.24 + rr(-0.04, 0.04), rr(0.2, 0.34), ['#d8483e', '#e8c23c', '#7a6ad0', '#e88aa8'][(i + j) % 4], 0.05);
  } },
  tallGrass: { n: 'Tall grass', p: 3, x: 'flat = true', b(m) { for (let i = 0; i < 14; i++) blade(m, rr(-0.19, 0.19), 0, rr(-0.19, 0.19), rr(0.28, 0.6), 0.03, rr(0.02, 0.12), rr(0, 6.3), i % 4 ? PALE : DRY); } },
  reeds: { n: 'Reeds', p: 5, x: 'flat = true', b(m) {
    for (let i = 0; i < 9; i++) blade(m, rr(-0.18, 0.18), 0, rr(-0.18, 0.18), rr(0.7, 1.15), 0.025, rr(0, 0.1), rr(0, 6.3), LEAF);
    for (let i = 0; i < 4; i++) { const x = rr(-0.14, 0.14), z = rr(-0.14, 0.14), h = rr(0.95, 1.3); rod(m, [x, 0, z], [x, h, z], 0.012, 0.01, PALE, 3); post(m, x, z, h - 0.02, h + 0.16, 0.03, 0.03, BARK, 5); }
  } },
  mushrooms: { n: 'Mushrooms', p: 6, x: 'flat = true', b(m) { for (const [x, z, s] of [[0, 0, 1], [0.14, 0.08, 0.7], [-0.1, 0.13, 0.55], [-0.08, -0.14, 0.8]]) { post(m, x, z, 0, 0.14 * s, 0.035 * s, 0.028 * s, BONE, 6); post(m, x, z, 0.14 * s, 0.22 * s, 0.11 * s, 0.03 * s, ['#b8342e', '#c43e36'], 7); } } },
  glowMushrooms: { n: 'Cave mushrooms', p: 12, x: 'flat = true', b(m) { for (const [x, z, s] of [[0, 0, 1.5], [0.15, -0.06, 1], [-0.12, 0.12, 0.8], [0.02, 0.17, 0.6], [-0.15, -0.1, 1.1]]) { post(m, x, z, 0, 0.16 * s, 0.03 * s, 0.022 * s, BONE, 5); post(m, x, z, 0.16 * s, 0.25 * s, 0.1 * s, 0.035 * s, ['#58c8d8', '#6ad8e4', '#48b0c8'], 6); } } },
  ivy: { n: 'Ivy', p: 10, rule: 'wall', fp: [2, 1], b(m) {  // wall: grows from the mount point down and aside
    for (const [x0, lean] of [[-0.3, -0.12], [0, 0.06], [0.28, 0.14]]) {
      const len = rr(0.9, 1.4); rod(m, [x0, 0.3, 0.012], [x0 + lean, 0.3 - len, 0.012], 0.012, 0.008, BARK, 3);
      for (let i = 0; i < 8; i++) { const t = i / 8, x = x0 + lean * t + rr(-0.13, 0.13), y = 0.3 - len * t + rr(-0.04, 0.04), s = rr(0.07, 0.11); tet(m, [x - s, y, 0.008], [x + s, y, 0.008], [x, y - s * 1.6, 0.012], [x, y - s * 0.3, 0.05], shade(pick(i % 3 ? DEEP : LEAF), rr(0.9, 1.1))); }
    }
  } },
  wheat: { n: 'Wheat', p: 8, x: 'flat = true', b(m) { for (let i = 0; i < 5; i++) for (let j = 0; j < 5; j++) { const x = -0.4 + i * 0.2 + rr(-0.04, 0.04), z = -0.4 + j * 0.2 + rr(-0.04, 0.04), h = rr(0.62, 0.8); blade(m, x, 0, z, h, 0.022, rr(0, 0.08), rr(0, 6.3), DRY); if ((i + j) % 2) post(m, x + 0.02, z, h - 0.14, h + 0.02, 0.022, 0.012, STRAW, 4); } } },
  cabbages: { n: 'Cabbages', p: 8, x: 'flat = true', b(m) { for (const x of [-0.25, 0.25]) for (const z of [-0.25, 0.25]) { blob(m, [x, 0.1, z], [0.13, 0.12, 0.13], PALE, { floor: 0, open: true, stacks: 3, segs: 6 }); for (let i = 0; i < 5; i++) blade(m, x, 0, z, 0.12, 0.07, 0.19, i / 5 * 2 * PI + 0.3, LEAF); } } },
  pumpkins: { n: 'Pumpkin patch', p: 10, b(m) {
    for (const [x, z, s] of [[-0.18, -0.1, 1], [0.24, 0.12, 0.75], [0.02, 0.3, 0.55]]) { blob(m, [x, 0.14 * s, z], [0.2 * s, 0.15 * s, 0.2 * s], ['#d8782a', '#cc6c22', '#e08634'], { floor: 0, stacks: 3, segs: 8, jitter: 0.04 }); post(m, x, z, 0.26 * s, 0.34 * s, 0.025, 0.015, DEEP, 4); }
    for (let i = 0; i < 6; i++) blade(m, rr(-0.35, 0.35), 0, rr(-0.35, 0.35), 0.1, 0.09, 0.14, rr(0, 6.3), LEAF);
  } },
  stump: { n: 'Tree stump', p: 6, b(m) { post(m, 0, 0, 0, 0.36, 0.34, 0.26, BARK, 8); post(m, 0, 0, 0.36, 0.37, 0.24, 0.24, ['#c2a070', '#b89664'], 8); for (let i = 0; i < 4; i++) { const a = i * PI / 2 + 0.4; rod(m, [cos(a) * 0.24, 0.1, sin(a) * 0.24], [cos(a) * 0.46, 0, sin(a) * 0.46], 0.09, 0.04, BARK, 4); } } },
  log: { n: 'Fallen log', p: 8, fp: [4, 1], b(m) { rod(m, [-0.9, 0.2, 0], [0.9, 0.17, 0.05], 0.2, 0.17, BARK, 8); rod(m, [0.3, 0.3, 0], [0.5, 0.56, -0.12], 0.06, 0.035, BARK, 5); blob(m, [-0.3, 0.38, 0], [0.22, 0.05, 0.14], LEAF, { stacks: 2, segs: 6 }); } },
  oak: { n: 'Oak tree', p: 60, fp: [2, 2], x: 'solids = [box(-0.3, 0, -0.3, 0.3, 2.2, 0.3)]', b(m) {
    trunk(m, 2.4, 0.3); rod(m, [0, 1.6, 0], [0.9, 2.5, 0.2], 0.12, 0.06, BARK, 5); rod(m, [0, 1.5, 0], [-0.8, 2.4, -0.3], 0.12, 0.06, BARK, 5);
    blob(m, [0, 3.3, 0], [1.5, 1.15, 1.5], LEAF, { stacks: 4, segs: 7 }); blob(m, [1.0, 2.8, 0.3], [0.95, 0.75, 0.95], DEEP, { stacks: 3, segs: 6 }); blob(m, [-0.95, 2.75, -0.35], [0.9, 0.7, 0.9], PALE, { stacks: 3, segs: 6 });
  } },
  birch: { n: 'Birch tree', p: 50, fp: [1, 1], x: 'solids = [box(-0.15, 0, -0.15, 0.15, 2.2, 0.15)]', b(m) {
    trunk(m, 3.4, 0.13, BIRCH, 0.15); for (const y of [0.5, 1.1, 1.9, 2.5]) box(m, 0.16, 0.04, 0.05, 0.02 + y * 0.044, y, 0.09 - y * 0.012, '#3a3632');
    blob(m, [0.15, 3.5, 0], [0.8, 1.0, 0.8], PALE, { stacks: 4, segs: 6 }); blob(m, [-0.2, 2.8, 0.25], [0.6, 0.6, 0.6], ['#a8c060', '#9ab655'], { stacks: 3, segs: 6 });
  } },
  pine: { n: 'Pine tree', p: 50, fp: [1, 1], x: 'solids = [box(-0.15, 0, -0.15, 0.15, 2.2, 0.15)]', b(m) { trunk(m, 1.3, 0.15); for (const [y, r, h] of [[0.9, 1.25, 1.9], [1.9, 0.98, 1.7], [2.9, 0.68, 1.5]]) rod(m, [0, y, 0], [0, y + h, 0], r, 0, DEEP, 7); } },
  willow: { n: 'Willow tree', p: 70, fp: [2, 2], x: 'solids = [box(-0.3, 0, -0.3, 0.3, 2.2, 0.3)]', b(m) {
    trunk(m, 2.3, 0.3, BARK, 0.2); blob(m, [0.2, 3.0, 0], [1.5, 0.8, 1.5], PALE, { stacks: 3, segs: 8 });
    for (let i = 0; i < 12; i++) { const a = i / 12 * 2 * PI, r = rr(1.1, 1.4), x = 0.2 + cos(a) * r, z = sin(a) * r, len = rr(1.2, 1.9); tet(m, [x - sin(a) * 0.2, 3.0, z + cos(a) * 0.2], [x + sin(a) * 0.2, 3.0, z - cos(a) * 0.2], [x + cos(a) * 0.1, 3.0 - len, z + sin(a) * 0.1], [x - cos(a) * 0.15, 2.9, z - sin(a) * 0.15], shade(pick(i % 2 ? PALE : LEAF), rr(0.85, 1.05))); }
  } },
  deadTree: { n: 'Dead tree', p: 30, fp: [1, 1], x: 'solids = [box(-0.2, 0, -0.2, 0.2, 2.2, 0.2)]', b(m) {
    const G = ['#6b6259', '#5f574f', '#776d63']; rod(m, [0, 0, 0], [0.12, 2.2, 0], 0.22, 0.1, G, 6);
    for (const [y, x, z, l] of [[1.5, 0.9, 0.2, 1.0], [1.8, -0.8, -0.2, 0.9], [2.1, 0.3, -0.6, 0.8], [2.2, 0.12, 0.1, 1.0]]) { const b = [x, y + l, z]; rod(m, [0.08, y, 0], b, 0.08, 0.035, G, 4); rod(m, b, [x * 1.5 + 0.1, y + l + 0.45, z * 1.5], 0.035, 0, G, 3); }
  } },
  sapling: { n: 'Sapling', p: 10, b(m) { rod(m, [0, 0, 0], [0.03, 1.0, 0], 0.03, 0.018, BARK, 4); blob(m, [0.03, 1.15, 0], [0.24, 0.3, 0.24], PALE, { stacks: 3, segs: 5 }); } },
  planter: { n: 'Planter box', p: 18, fp: [2, 1], b(m) {
    planks(m, 3, 0.96, 0.3, 0.04, 0.17, 0.2, WOOD); planks(m, 3, 0.96, 0.3, 0.04, 0.17, -0.2, WOOD); for (const x of [-0.46, 0.46]) box(m, 0.04, 0.3, 0.36, x, 0.17, 0, pick(DARK));
    box(m, 0.88, 0.04, 0.36, 0, 0.28, 0, '#4a3626'); for (let i = 0; i < 5; i++) flower(m, -0.34 + i * 0.17, rr(-0.08, 0.08), rr(0.16, 0.28), pick(['#d8483e', '#e8c23c', '#f4f0e4']), 0.3);
    for (let i = 0; i < 6; i++) blade(m, rr(-0.38, 0.38), 0.3, rr(-0.12, 0.12), rr(0.1, 0.2), 0.03, 0.05, rr(0, 6.3), LEAF);
  } },
};

const WORK = 'open_segments = [2, 3, 4, 5]';
const STATIONS = {
  loom: { n: 'Loom', p: 110, x: `station = "weave", ${WORK}`, b(m) {
    for (const x of [-0.6, 0.6]) { box(m, 0.08, 1.5, 0.08, x, 0.75, -0.2, pick(DARK)); box(m, 0.08, 0.9, 0.08, x, 0.45, 0.25, pick(DARK)); box(m, 0.06, 0.08, 0.6, x, 0.84, 0.02, pick(WOOD)); box(m, 0.06, 0.06, 0.55, x, 0.1, 0.02, pick(DARK)); }
    box(m, 1.28, 0.08, 0.08, 0, 1.46, -0.2, WOOD[0]); rod(m, [-0.62, 0.86, 0.25], [0.62, 0.86, 0.25], 0.06, 0.06, WOOD, 8); rod(m, [-0.62, 1.2, -0.2], [0.62, 1.2, -0.2], 0.05, 0.05, WOOD, 8);
    for (let i = 0; i < 14; i++) rod(m, [-0.5 + i * 0.077, 1.2, -0.16], [-0.5 + i * 0.077, 0.9, 0.22], 0.006, 0.006, LINEN[0], 3);
    box(m, 1.0, 0.012, 0.2, 0, 0.925, 0.16, '#8a2f3a', { rot: [0.67, 0, 0] }); box(m, 1.1, 0.3, 0.03, 0, 1.0, -0.02, WOOD[2]);
    box(m, 0.5, 0.05, 0.26, 0, 0.45, 0.55, WOOD[1]); for (const x of [-0.2, 0.2]) box(m, 0.05, 0.43, 0.22, x, 0.215, 0.55, pick(DARK));
  } },
  alchemyTable: { n: 'Alchemy table', p: 150, x: `station = "alchemy", ${WORK}`, b(m) {
    planks(m, 4, 1.4, 0.06, 0.7, 0.8, 0, DARK); legs(m, 1.3, 0.62, 0.77, 0.08); box(m, 1.2, 0.04, 0.5, 0, 0.3, 0, WOOD[1]);
    post(m, -0.42, -0.05, 0.83, 0.86, 0.1, 0.1, IRON, 6); post(m, -0.42, -0.05, 0.86, 0.9, 0.03, 0.03, FIRE[0], 5);
    blob(m, [-0.42, 1.04, -0.05], [0.11, 0.11, 0.11], ['#7ac08a', '#68b07a'], { stacks: 3, segs: 6, jitter: 0.03 }); post(m, -0.42, -0.05, 1.12, 1.26, 0.035, 0.04, '#a8c8c0', 6);
    rod(m, [-0.42, 1.24, -0.05], [0.0, 1.0, -0.1], 0.015, 0.015, BRASS, 4); post(m, 0.02, -0.1, 0.83, 1.0, 0.07, 0.05, '#a8c8c0', 6);
    for (const [x, z, c, s] of [[0.3, -0.2, '#8a4ac0', 1.3], [0.45, -0.12, '#c04a4a', 1], [0.56, -0.24, '#4a8ac0', 1.5], [0.35, 0.1, '#d8b040', 0.9]]) bottle(m, x, 0.83, z, c, s);
    box(m, 0.26, 0.03, 0.2, 0.1, 0.845, 0.18, LINEN[0], { rot: [0, 0.2, 0] }); post(m, -0.1, 0.2, 0.83, 0.9, 0.06, 0.08, STONE, 7); rod(m, [-0.1, 0.88, 0.2], [-0.04, 0.98, 0.24], 0.015, 0.02, STONE[2], 4);
    for (let i = 0; i < 3; i++) bottle(m, -0.4 + i * 0.3, 0.32, 0.05, pick(['#6f8f86', '#8a4a4a', '#7a8a4a']), 1.4); box(m, 0.3, 0.16, 0.24, 0.4, 0.4, 0, WOOD[2]);
  } },
  tanningRack: { n: 'Tanning rack', p: 70, x: `station = "tan", ${WORK}`, b(m) {
    for (const x of [-0.65, 0.65]) { rod(m, [x, 0, 0.3], [x, 1.5, -0.2], 0.04, 0.035, DARK, 5); rod(m, [x, 0, -0.35], [x, 0.9, -0.03], 0.035, 0.03, DARK, 5); }
    rod(m, [-0.7, 1.45, -0.18], [0.7, 1.45, -0.18], 0.035, 0.035, WOOD, 5); rod(m, [-0.7, 0.25, 0.22], [0.7, 0.25, 0.22], 0.035, 0.035, WOOD, 5);
    const lean = Math.atan2(0.4, 1.2);
    box(m, 0.9, 0.95, 0.02, 0, 0.85, 0.035, HIDE[0], { rot: [-lean, 0, 0] }); for (const [sx, sy] of [[-1, 1], [1, 1], [-1, -1], [1, -1]]) box(m, 0.22, 0.2, 0.018, sx * 0.5, 0.85 + sy * 0.48, 0.035 - sy * 0.16, HIDE[1], { rot: [-lean, 0, sx * sy * 0.6] });
    post(m, 0.5, 0.55, 0, 0.3, 0.16, 0.19, WOOD, 8); post(m, 0.5, 0.55, 0.3, 0.305, 0.16, 0.16, '#6a5a3a', 8); rod(m, [-0.5, 0.04, 0.5], [-0.2, 0.04, 0.58], 0.02, 0.02, WOOD, 4); box(m, 0.03, 0.02, 0.14, -0.2, 0.04, 0.58, IRON[2]);
  } },
  bakeOven: { n: 'Bread oven', p: 180, x: `station = "bake", ${WORK}`, b(m) {
    for (let i = 0; i < 3; i++) box(m, 0.48, 0.5, 1.2, -0.5 + i * 0.5, 0.25, -0.12, pick(STONE)); box(m, 1.56, 0.08, 1.3, 0, 0.54, -0.1, STONE[2]);
    blob(m, [0, 0.58, -0.18], [0.72, 0.78, 0.58], ['#b8a890', '#ad9d85', '#c2b29a'], { floor: 0.58, open: true, stacks: 4, segs: 8, jitter: 0.03 });
    box(m, 0.52, 0.36, 0.1, 0, 0.78, 0.38, '#2a2624', { taper: 0.75 }); box(m, 0.62, 0.08, 0.14, 0, 1.0, 0.4, STONE[0]); box(m, 0.3, 0.05, 0.05, 0, 0.64, 0.4, FIRE[0]);
    box(m, 0.3, 0.9, 0.3, 0, 1.75, -0.4, STONE[1], { taper: 0.8 });
    rod(m, [0.62, 0.05, 0.62], [0.72, 1.5, 0.2], 0.02, 0.02, WOOD, 5); box(m, 0.26, 0.02, 0.3, 0.61, 0.08, 0.66, WOOD[2], { rot: [0.3, 0, 0] });
    for (const x of [-0.55, -0.32]) blob(m, [x, 0.64, 0.38], [0.1, 0.06, 0.07], ['#c8964a', '#b98840'], { stacks: 2, segs: 6, jitter: 0.04 });
  } },
  altar: { n: 'Altar', p: 200, x: `station = "pray", open_segments = [0, 1, 2, 3, 4, 5, 6, 7]`, b(m) {
    box(m, 1.5, 0.12, 0.8, 0, 0.06, 0, STONE[1]); box(m, 1.2, 0.72, 0.56, 0, 0.48, 0, STONE[0], { taper: 0.92 }); box(m, 1.44, 0.1, 0.72, 0, 0.89, 0, STONE[2]);
    box(m, 0.7, 0.012, 0.74, 0, 0.946, 0, '#7a2a3a'); box(m, 0.7, 0.3, 0.012, 0, 0.8, 0.366, '#7a2a3a'); box(m, 0.2, 0.2, 0.016, 0, 0.8, 0.368, GOLD[0], { rot: [0, 0, PI / 4] });
    for (const x of [-0.55, 0.55]) { post(m, x, 0, 0.94, 0.97, 0.06, 0.05, BRASS, 6); post(m, x, 0, 0.97, 1.12, 0.02, 0.03, BRASS, 6); candleAt(m, x, 1.12, 0, 0.16); }
    post(m, 0, -0.08, 0.95, 0.99, 0.1, 0.06, GOLD, 8); post(m, 0, -0.08, 0.99, 1.07, 0.06, 0.13, GOLD, 8);
  } },
  grindstone: { n: 'Grindstone', p: 80, x: `station = "grind", ${WORK}`, b(m) {
    for (const x of [-0.2, 0.2]) { rod(m, [x, 0, -0.35], [x, 0.72, -0.04], 0.04, 0.035, DARK, 5); rod(m, [x, 0, 0.35], [x, 0.72, 0.04], 0.04, 0.035, DARK, 5); box(m, 0.06, 0.05, 0.6, x, 0.2, 0, pick(WOOD)); }
    rod(m, [-0.07, 0.7, 0], [0.07, 0.7, 0], 0.36, 0.36, STONE, 12); rod(m, [-0.3, 0.7, 0], [0.3, 0.7, 0], 0.03, 0.03, IRON, 5);
    rod(m, [0.3, 0.7, 0], [0.3, 0.55, 0.1], 0.015, 0.015, IRON, 4); rod(m, [0.3, 0.55, 0.1], [0.42, 0.55, 0.1], 0.02, 0.02, WOOD, 5);
    box(m, 0.3, 0.12, 0.2, 0, 0.3, 0, WOOD[1]); box(m, 0.26, 0.01, 0.16, 0, 0.365, 0, WATER);
    box(m, 0.36, 0.04, 0.24, 0, 0.42, 0.56, WOOD[0]); for (const x of [-0.14, 0.14]) box(m, 0.04, 0.4, 0.2, x, 0.2, 0.56, pick(DARK));
  } },
  carpenterBench: { n: "Carpenter's bench", p: 100, x: `station = "carpentry", ${WORK}`, b(m) {
    planks(m, 4, 1.9, 0.09, 0.8, 0.84); legs(m, 1.8, 0.7, 0.8, 0.1); box(m, 1.7, 0.06, 0.08, 0, 0.3, -0.3, DARK[0]); box(m, 1.7, 0.06, 0.08, 0, 0.3, 0.3, DARK[0]);
    box(m, 0.16, 0.14, 0.14, -0.8, 0.82, 0.44, WOOD[2]); rod(m, [-0.8, 0.82, 0.5], [-0.8, 0.82, 0.66], 0.015, 0.015, IRON, 5); rod(m, [-0.88, 0.82, 0.64], [-0.72, 0.82, 0.64], 0.012, 0.012, WOOD, 4);
    box(m, 1.1, 0.045, 0.16, 0.2, 0.91, 0.05, '#c9a878', { rot: [0, 0.1, 0] });
    box(m, 0.45, 0.1, 0.012, -0.3, 0.94, -0.22, IRON[2], { rot: [0, 0.2, 0] }); box(m, 0.12, 0.09, 0.03, -0.56, 0.945, -0.27, WOOD[0], { rot: [0, 0.2, 0] });
    box(m, 0.2, 0.07, 0.06, 0.7, 0.925, -0.2, WOOD[1]); rod(m, [0.5, 0.91, 0.3], [0.78, 0.91, 0.25], 0.016, 0.016, WOOD, 5); box(m, 0.06, 0.06, 0.12, 0.78, 0.92, 0.25, IRON[0]);
    for (let i = 0; i < 5; i++) blob(m, [rr(-0.5, 0.6), 0.03, rr(0.5, 0.62)], [0.07, 0.03, 0.05], ['#d8c090', '#cdb484'], { stacks: 2, segs: 5 });
    for (let i = 0; i < 3; i++) box(m, 1.2, 0.04, 0.14, 0.1, 0.35 + i * 0.045, rr(-0.1, 0.1), pick(WOOD), { rot: [0, rr(-0.06, 0.06), 0] });
  } },
  potteryWheel: { n: "Potter's wheel", p: 90, x: `station = "pottery", ${WORK}`, b(m) {
    legs(m, 0.8, 0.7, 0.5, 0.07); planks(m, 3, 0.9, 0.05, 0.8, 0.52); post(m, 0, 0, 0.12, 0.17, 0.32, 0.32, STONE, 10); post(m, 0, 0, 0.17, 0.62, 0.035, 0.035, IRON, 5);
    post(m, 0, 0, 0.62, 0.66, 0.24, 0.24, WOOD, 10); post(m, 0, 0, 0.66, 0.78, 0.07, 0.11, CLAY, 8); post(m, 0, 0, 0.78, 0.88, 0.11, 0.08, CLAY, 8);
    post(m, 0.33, -0.28, 0.545, 0.63, 0.07, 0.08, WOOD, 7); post(m, 0.33, -0.28, 0.63, 0.635, 0.07, 0.07, WATER, 7); blob(m, [-0.32, 0.6, -0.26], [0.1, 0.07, 0.09], CLAY, { floor: 0.545, stacks: 3, segs: 6 });
    box(m, 0.4, 0.05, 0.28, 0, 0.42, 0.62, WOOD[1]); for (const x of [-0.15, 0.15]) box(m, 0.04, 0.4, 0.24, x, 0.2, 0.62, pick(DARK));
  } },
  scribeDesk: { n: "Scribe's desk", p: 120, x: `station = "scribe", ${WORK}`, b(m) {
    for (const x of [-0.48, 0.48]) box(m, 0.06, 0.95, 0.6, x, 0.475, -0.05, pick(DARK)); box(m, 0.96, 0.5, 0.03, 0, 0.6, -0.33, DARK[1]); box(m, 0.92, 0.04, 0.56, 0, 0.5, -0.05, WOOD[1]);
    box(m, 1.06, 0.04, 0.7, 0, 1.02, -0.03, WOOD[0], { rot: [0.25, 0, 0] }); box(m, 1.06, 0.05, 0.04, 0, 0.955, 0.31, DARK[0]);
    box(m, 0.4, 0.012, 0.5, -0.15, 1.05, 0.0, LINEN[0], { rot: [0.25, 0, 0] }); for (let i = 0; i < 5; i++) box(m, 0.3, 0.004, 0.012, -0.15, 1.118 - i * 0.022, -0.15 + i * 0.086, '#3a3632', { rot: [0.25, 0, 0] });
    post(m, 0.36, -0.22, 1.1, 1.17, 0.035, 0.03, IRON, 6); rod(m, [0.36, 1.16, -0.22], [0.44, 1.4, -0.3], 0.008, 0.02, BONE, 3); candleAt(m, -0.42, 1.115, -0.26, 0.14);
    books(m, -0.42, 0.42, 0.52, -0.1, 0.3, 0.26);
    planks(m, 2, 0.36, 0.04, 0.3, 0.46, 0.62, WOOD); for (const x of [-0.14, 0.14]) for (const z of [0.5, 0.74]) box(m, 0.04, 0.44, 0.04, x, 0.22, z, pick(DARK));
  } },
  butcherBlock: { n: "Butcher's block", p: 85, x: `station = "butcher", ${WORK}`, b(m) {
    legs(m, 0.86, 0.66, 0.6, 0.1); planks(m, 5, 0.96, 0.26, 0.76, 0.73, 0, ['#b8936a', '#ad8860', '#c29d74']); box(m, 0.9, 0.04, 0.6, 0, 0.2, 0, DARK[0]);
    box(m, 0.2, 0.14, 0.012, -0.25, 0.94, 0.05, IRON[2], { rot: [0, 0.3, 0.25] }); rod(m, [-0.18, 0.99, 0.03], [-0.02, 1.02, -0.02], 0.018, 0.018, DARK, 5);
    blob(m, [0.22, 0.92, 0], [0.18, 0.07, 0.12], ['#b84a48', '#a84040', '#c45a55'], { floor: 0.86, stacks: 3, segs: 6 }); rod(m, [0.36, 0.9, 0], [0.48, 0.9, 0.02], 0.02, 0.03, BONE, 5);
    for (const [x, c] of [[-0.3, IRON[2]], [-0.18, IRON[0]]]) { box(m, 0.03, 0.26, 0.01, x, 0.42, 0.385, c); box(m, 0.035, 0.1, 0.025, x, 0.58, 0.385, DARK[0]); }
    post(m, 0.3, 0.2, 0.86, 0.9, 0.06, 0.08, IRON, 6);
  } },
};

const SURF = 'pickupable = true', LOOT = 'pickupable = true, theme = "Loot"';
const PROPS = {
  // ----- Dungeon
  cage: { n: 'Cage', p: 90, g: 'Dungeon', b(m) {
    box(m, 1.0, 0.06, 1.0, 0, 0.03, 0, IRON[1]); box(m, 1.0, 0.06, 1.0, 0, 1.87, 0, IRON[1]);
    for (let i = 0; i < 16; i++) { const s = Math.floor(i / 4), t = -0.45 + (i % 4) * 0.3 + (s % 2 ? 0 : 0), p = [[t, -0.47], [0.47, t], [-t, 0.47], [-0.47, -t]][s]; post(m, p[0], p[1], 0.06, 1.84, 0.02, 0.02, IRON, 4); }
    for (const [x, z, w, d] of [[0, -0.47, 1, 0.04], [0, 0.47, 1, 0.04], [-0.47, 0, 0.04, 1], [0.47, 0, 0.04, 1]]) box(m, w, 0.04, d, x, 0.95, z, IRON[2]);
    box(m, 0.1, 0.14, 0.05, 0.3, 0.95, 0.5, BRASS[0]);
  } },
  shackles: { n: 'Shackles', p: 20, g: 'Dungeon', rule: 'wall', fp: [2, 1], b(m) {
    for (const x of [-0.3, 0.3]) { box(m, 0.12, 0.12, 0.03, x, 0.3, 0.015, IRON[1]); hoop(m, 0, 0.03, 4, 0.012, IRON, x, 0); for (let i = 0; i < 7; i++) box(m, i % 2 ? 0.02 : 0.045, 0.07, i % 2 ? 0.045 : 0.02, x, 0.24 - i * 0.06, 0.04, pick(IRON));
      rod(m, [x - 0.06, -0.22, 0.04], [x + 0.06, -0.22, 0.04], 0.05, 0.05, IRON, 6); }
  } },
  bones: { n: 'Bones', p: 5, g: 'Dungeon', x: 'flat = true', b(m) {
    blob(m, [-0.12, 0.09, 0.05], [0.09, 0.09, 0.11], BONE, { floor: 0, stacks: 3, segs: 6, jitter: 0.05 }); box(m, 0.09, 0.05, 0.05, -0.12, 0.035, 0.15, BONE[1]);
    for (const [x, z, a] of [[0.15, 0, 0.5], [0.1, -0.18, 2.1], [0.22, 0.16, 1.2]]) { const dx = cos(a) * 0.15, dz = sin(a) * 0.15; rod(m, [x - dx, 0.025, z - dz], [x + dx, 0.025, z + dz], 0.018, 0.018, BONE, 4); for (const s of [-1, 1]) box(m, 0.05, 0.04, 0.05, x + s * dx, 0.025, z + s * dz, BONE[0], { rot: [0, -a, 0] }); }
    for (let i = 0; i < 4; i++) rod(m, [-0.2 + i * 0.05, 0.01, -0.2], [-0.2 + i * 0.05, 0.1, -0.1], 0.01, 0.008, BONE, 3);
  } },
  coffin: { n: 'Coffin', p: 60, g: 'Dungeon', b(m) {
    const D = ['#5a4230', '#4f3a2a', '#644a36']; box(m, 0.62, 0.36, 0.6, 0, 0.18, -0.65, D[0], { taper: 1 }); box(m, 0.72, 0.36, 0.5, 0, 0.18, -0.15, D[1]); box(m, 0.6, 0.36, 0.95, 0, 0.18, 0.5, D[2]);
    box(m, 0.66, 0.05, 1.9, 0, 0.385, 0, D[1], { rot: [0, 0.12, 0] }); box(m, 0.08, 0.012, 0.6, 0, 0.415, 0.05, BRASS[0], { rot: [0, 0.12, 0] }); box(m, 0.34, 0.012, 0.08, 0, 0.415, -0.1, BRASS[0], { rot: [0, 0.12, 0] });
  } },
  sarcophagus: { n: 'Sarcophagus', p: 180, g: 'Dungeon', b(m) {
    box(m, 1.0, 0.14, 2.0, 0, 0.07, 0, STONE[1]); box(m, 0.86, 0.62, 1.86, 0, 0.45, 0, STONE[0]); box(m, 0.96, 0.12, 1.96, 0, 0.82, 0, STONE[2]); box(m, 0.8, 0.1, 1.8, 0, 0.93, 0, STONE[1], { taper: 0.8 });
    blob(m, [0, 0.98, -0.55], [0.14, 0.09, 0.16], STONE, { floor: 0.97, stacks: 3, segs: 6, jitter: 0.03 }); box(m, 0.4, 0.1, 0.9, 0, 1.0, 0.12, STONE[2], { taper: 0.6 }); box(m, 0.06, 0.03, 0.9, 0, 1.065, 0.12, STONE[0]);
    for (const z of [-0.6, 0, 0.6]) for (const x of [-0.435, 0.435]) box(m, 0.02, 0.4, 0.3, x, 0.45, z, STONE[2]);
  } },
  urn: { n: 'Urn', p: 25, g: 'Dungeon', b(m) { const U = ['#6a6460', '#5f5a56']; post(m, 0, 0, 0, 0.05, 0.1, 0.09, U, 8); post(m, 0, 0, 0.05, 0.3, 0.09, 0.2, U, 8); post(m, 0, 0, 0.3, 0.5, 0.2, 0.1, U, 8); post(m, 0, 0, 0.5, 0.56, 0.1, 0.13, U, 8); post(m, 0, 0, 0.56, 0.6, 0.11, 0.03, CLAY, 8); box(m, 0.42, 0.03, 0.02, 0, 0.3, 0, BRASS[0]); box(m, 0.02, 0.03, 0.42, 0, 0.3, 0, BRASS[0]); } },
  cobweb: { n: 'Cobweb', p: 2, g: 'Dungeon', rule: 'wall', b(m) {
    const W = '#d8d8d0'; for (let i = 0; i < 5; i++) { const a = -PI / 2 + i / 4 * PI; rod(m, [0, 0.2, 0.005], [sin(a) * 0.3, 0.2 - cos(a) * 0.45 + (i % 2 ? 0 : 0.1), 0.01], 0.004, 0.004, W, 3); }
    for (const r of [0.14, 0.26, 0.38]) for (let i = 0; i < 4; i++) { const a = -PI / 2 + i / 4 * PI, b = -PI / 2 + (i + 1) / 4 * PI; rod(m, [sin(a) * r * 0.66, 0.2 - cos(a) * r, 0.008], [sin(b) * r * 0.66, 0.2 - cos(b) * r, 0.008], 0.004, 0.004, W, 3); }
  } },
  brokenCrate: { n: 'Broken crate', p: 5, g: 'Dungeon', b(m) {
    box(m, 0.7, 0.04, 0.7, 0, 0.02, 0, WOOD[1]); planks(m, 4, 0.7, 0.5, 0.04, 0.27, -0.33, WOOD); for (const x of [-0.33, 0.33]) for (let i = 0; i < 3; i++) box(m, 0.04, 0.5 - i * 0.14 * (x > 0 ? 1 : 0.3), 0.2, x, 0.27 - i * 0.07 * (x > 0 ? 1 : 0.3), -0.22 + i * 0.22, pick(WOOD));
    box(m, 0.6, 0.04, 0.14, 0.1, 0.07, 0.42, WOOD[2], { rot: [0.2, 0.5, 0] }); box(m, 0.4, 0.04, 0.12, -0.3, 0.05, 0.3, DARK[1], { rot: [0, -0.9, 0.1] }); for (const x of [-0.33, 0.33]) box(m, 0.05, 0.54, 0.05, x, 0.27, -0.33, pick(DARK));
  } },
  brazier: { n: 'Brazier', p: 45, g: 'Dungeon', b(m) {
    for (let i = 0; i < 3; i++) { const a = i / 3 * 2 * PI; rod(m, [cos(a) * 0.3, 0, sin(a) * 0.3], [cos(a) * 0.12, 0.72, sin(a) * 0.12], 0.025, 0.02, IRON, 5); }
    post(m, 0, 0, 0.68, 0.74, 0.1, 0.26, IRON, 8); post(m, 0, 0, 0.74, 0.92, 0.26, 0.32, IRON, 8); hoop(m, 0.92, 0.32, 8, 0.02, IRON[2]);
    for (let i = 0; i < 10; i++) box(m, 0.1, 0.08, 0.1, rr(-0.18, 0.18), 0.92, rr(-0.18, 0.18), i % 3 ? pick(COAL) : pick(FIRE), { rot: [rr(0, 1), rr(0, 3), 0] });
  } },
  gargoyle: { n: 'Gargoyle', p: 120, g: 'Dungeon', b(m) {
    box(m, 0.6, 0.3, 0.6, 0, 0.15, 0, STONE[1]); box(m, 0.7, 0.06, 0.7, 0, 0.33, 0, STONE[2]);
    blob(m, [0, 0.62, -0.05], [0.2, 0.28, 0.22], STONE, { floor: 0.36, stacks: 3, segs: 6, jitter: 0.05 }); blob(m, [0, 0.98, 0.1], [0.15, 0.14, 0.17], STONE, { stacks: 3, segs: 6, jitter: 0.05 }); box(m, 0.12, 0.08, 0.14, 0, 0.93, 0.26, STONE[0], { taper: 0.7 });
    for (const s of [-1, 1]) { rod(m, [s * 0.08, 1.08, 0.08], [s * 0.16, 1.26, 0.0], 0.035, 0, STONE, 4); tet(m, [s * 0.12, 0.9, -0.2], [s * 0.6, 1.2, -0.35], [s * 0.5, 0.55, -0.3], [s * 0.2, 0.5, -0.24], shade(pick(STONE), 0.9)); rod(m, [s * 0.16, 0.5, 0.05], [s * 0.18, 0.37, 0.24], 0.06, 0.05, STONE, 5); }
  } },
  // ----- Yard
  cart: { n: 'Cart', p: 120, g: 'Yard', fp: [3, 6], b(m) {
    planks(m, 4, 1.0, 0.05, 1.7, 0.62); for (const x of [-0.5, 0.5]) { box(m, 0.04, 0.34, 1.7, x, 0.8, 0, pick(WOOD)); wheel(m, x * 1.14, 0.42, 0.1, 0.42, 0.07); }
    box(m, 1.0, 0.34, 0.04, 0, 0.8, -0.85, WOOD[2]); rod(m, [-0.6, 0.42, 0.1], [0.6, 0.42, 0.1], 0.03, 0.03, IRON, 5);
    for (const x of [-0.42, 0.42]) rod(m, [x, 0.6, 0.85], [x, 0.4, 1.48], 0.03, 0.025, DARK, 5); box(m, 0.06, 0.6, 0.06, 0, 0.3, -0.7, DARK[0]);
    sackAt(m, -0.2, 0.645, -0.4, 0.8); sackAt(m, 0.2, 0.645, -0.1, 0.7, LINEN); box(m, 0.36, 0.3, 0.36, 0.15, 0.8, 0.5, WOOD[0]);
  } },
  signpost: { n: 'Signpost', p: 20, g: 'Yard', fp: [1, 1], x: 'solids = [box(-0.1, 0, -0.1, 0.1, 2.1, 0.1)]', b(m) {
    post(m, 0, 0, 0, 2.1, 0.05, 0.04, DARK, 6); post(m, 0, 0, 0, 0.12, 0.12, 0.08, STONE, 6);
    for (const [y, s, a] of [[1.85, 1, 0.1], [1.6, -1, -0.15], [1.35, 1, 0.5]]) { box(m, 0.6, 0.16, 0.03, s * 0.28 * cos(a), y, -s * 0.28 * sin(a) + 0.03, pick(WOOD), { rot: [0, a, 0] }); tet(m, [s * 0.58 * cos(a), y + 0.08, -s * 0.58 * sin(a) + 0.03 - 0.015], [s * 0.58 * cos(a), y - 0.08, -s * 0.58 * sin(a) + 0.03 - 0.015], [s * 0.7 * cos(a), y, -s * 0.7 * sin(a) + 0.03], [s * 0.58 * cos(a), y, -s * 0.58 * sin(a) + 0.045], shade(WOOD[1], 1)); }
  } },
  waterTrough: { n: 'Water trough', p: 35, g: 'Yard', fp: [4, 2], b(m) {
    prism(m, [[-0.3, 0.5], [-0.24, 0.12], [0.24, 0.12], [0.3, 0.5]], -0.9, 0.9, WOOD); box(m, 1.7, 0.01, 0.5, 0, 0.44, 0, WATER);
    for (const x of [-0.7, 0.7]) { box(m, 0.08, 0.12, 0.66, x, 0.06, 0, pick(DARK)); box(m, 0.05, 0.5, 0.05, x, 0.3, 0.3, pick(DARK)); box(m, 0.05, 0.5, 0.05, x, 0.3, -0.3, pick(DARK)); }
  } },
  hayBale: { n: 'Hay bale', p: 8, g: 'Yard', b(m) { box(m, 0.96, 0.5, 0.6, 0, 0.25, 0, STRAW[0]); for (const x of [-0.3, 0.3]) for (const [w, h, d, y, z] of [[0.03, 0.52, 0.01, 0.25, 0.3], [0.03, 0.52, 0.01, 0.25, -0.3], [0.03, 0.01, 0.62, 0.505, 0]]) box(m, w, h, d, x, y, z, DARK[1]); for (let i = 0; i < 8; i++) blade(m, rr(-0.45, 0.45), 0.5, rr(-0.26, 0.26), 0.07, 0.02, 0.05, rr(0, 6.3), STRAW); } },
  hayStack: { n: 'Hay stack', p: 15, g: 'Yard', b(m) { blob(m, [0, 0.5, 0], [0.72, 0.85, 0.72], STRAW, { floor: 0, open: true, stacks: 4, segs: 8, jitter: 0.08 }); rod(m, [0.4, 0, 0.5], [0.1, 1.5, 0.1], 0.02, 0.02, DARK, 4); for (const s of [-1, 0, 1]) rod(m, [0.1, 1.5, 0.1], [0.04 + s * 0.07, 1.74, 0.03], 0.012, 0.005, IRON, 3); } },
  woodpile: { n: 'Woodpile', p: 12, g: 'Yard', fp: [3, 1], b(m) {
    for (let r = 0; r < 4; r++) for (let i = 0; i < 6 - r; i++) rod(m, [-0.62 + r * 0.115 + i * 0.23, 0.11 + r * 0.2, -0.24], [-0.62 + r * 0.115 + i * 0.23, 0.11 + r * 0.2, 0.24], 0.11, 0.11, r + i & 1 ? BARK : ['#c2a070', '#8a6a48'], 6);
    for (const x of [-0.72, 0.72]) box(m, 0.05, 0.6, 0.05, x, 0.3, 0, pick(DARK));
  } },
  streetLamp: { n: 'Street lamp', p: 60, g: 'Yard', fp: [1, 1], x: 'solids = [box(-0.15, 0, -0.15, 0.15, 2.6, 0.15)]', b(m) {
    post(m, 0, 0, 0, 0.14, 0.14, 0.09, IRON, 8); post(m, 0, 0, 0.14, 2.5, 0.05, 0.035, IRON, 6); rod(m, [0, 2.4, 0], [0, 2.62, 0.35], 0.022, 0.022, IRON, 4);
    box(m, 0.22, 0.03, 0.22, 0, 2.6, 0.35, IRON[2], { taper: 0.5 }); box(m, 0.14, 0.22, 0.14, 0, 2.47, 0.35, '#ffd98a'); for (const x of [-0.08, 0.08]) for (const z of [0.27, 0.43]) box(m, 0.02, 0.24, 0.02, x, 2.47, z, IRON[0]); box(m, 0.2, 0.03, 0.2, 0, 2.345, 0.35, IRON[1]);
  } },
  beehive: { n: 'Beehive', p: 40, g: 'Yard', b(m) {
    planks(m, 3, 0.6, 0.05, 0.6, 0.38); legs(m, 0.5, 0.5, 0.36, 0.06);
    for (const [y, r0, r1] of [[0.4, 0.24, 0.27], [0.53, 0.27, 0.25], [0.66, 0.25, 0.2], [0.79, 0.2, 0.12], [0.9, 0.12, 0.03]]) post(m, 0, 0, y, y + 0.125, r0, r1, STRAW, 9); box(m, 0.08, 0.06, 0.03, 0, 0.46, 0.255, COAL[0]);
  } },
  scarecrow: { n: 'Scarecrow', p: 25, g: 'Yard', fp: [1, 1], x: 'solids = [box(-0.1, 0, -0.1, 0.1, 2.1, 0.1)]', b(m) {
    post(m, 0, 0, 0, 1.9, 0.035, 0.03, DARK, 5); rod(m, [-0.7, 1.4, 0], [0.7, 1.4, 0], 0.03, 0.03, DARK, 5);
    box(m, 0.5, 0.6, 0.2, 0, 1.2, 0, '#7a5a8a', { taper: 0.85 }); for (const s of [-1, 1]) { box(m, 0.44, 0.16, 0.16, s * 0.42, 1.4, 0, '#7a5a8a'); for (let i = 0; i < 3; i++) blade(m, s * 0.66, 1.4, rr(-0.04, 0.04), 0.02, 0.03, s * 0.16, 0, STRAW); }
    sackAt(m, 0, 1.52, 0, 0.62, ['#d0b888', '#c6ae7e']); post(m, 0, 0, 1.86, 1.89, 0.3, 0.3, STRAW, 9); post(m, 0, 0, 1.89, 2.1, 0.16, 0.04, STRAW, 8);
    for (let i = 0; i < 6; i++) blade(m, rr(-0.2, 0.2), 0.9, rr(-0.08, 0.08), -0.16, 0.03, rr(-0.05, 0.05), 0, STRAW);
  } },
  trainingDummy: { n: 'Training dummy', p: 45, g: 'Yard', fp: [2, 2], b(m) {
    box(m, 0.7, 0.06, 0.1, 0, 0.03, 0, DARK[0]); box(m, 0.1, 0.06, 0.7, 0, 0.03, 0, DARK[1]); post(m, 0, 0, 0, 1.2, 0.05, 0.045, DARK, 6);
    post(m, 0, 0, 0.85, 1.5, 0.2, 0.24, ['#c8ae7a', '#bda270'], 8); post(m, 0, 0, 1.5, 1.56, 0.24, 0.1, ['#c8ae7a'], 8); blob(m, [0, 1.72, 0], [0.15, 0.17, 0.15], ['#c8ae7a', '#bda270'], { stacks: 3, segs: 6, jitter: 0.04 });
    rod(m, [-0.6, 1.38, 0], [0.6, 1.38, 0], 0.04, 0.04, DARK, 5); for (const y of [1.0, 1.3]) post(m, 0, 0, y, y + 0.03, 0.245, 0.245, DARK[0], 8); box(m, 0.16, 0.16, 0.01, 0, 1.2, 0.235, RED);
  } },
  archeryTarget: { n: 'Archery target', p: 40, g: 'Yard', fp: [2, 2], b(m) {
    for (const x of [-0.35, 0.35]) rod(m, [x, 0, 0.2], [x * 0.3, 1.45, -0.08], 0.03, 0.025, DARK, 5); rod(m, [0, 0, -0.5], [0, 1.4, -0.1], 0.03, 0.025, DARK, 5);
    const t = [0, 0.95, 0.02], n = [0, 0.19, 1]; let r = 0.42;
    for (const [c, d] of [[STRAW[0], 0.1], ['#f0ece0', 0.02], ['#2a2a2a', 0.02], [BLUE, 0.02], [RED, 0.02], [GOLD[0], 0.02]]) { rod(m, t.slice(), t.map((v, i) => v + n[i] * d), r, r, c, 12); t.forEach((v, i) => t[i] = v + n[i] * d); r -= c === STRAW[0] ? 0.03 : 0.08; }
    rod(m, [0.1, 1.05, 0.2], [0.2, 1.2, 0.62], 0.008, 0.008, WOOD, 3);
  } },
  // ----- Props: kitchen
  potRack: { n: 'Pots and pans', p: 30, rule: 'wall', fp: [2, 1], b(m) {
    box(m, 0.9, 0.06, 0.03, 0, 0.2, 0.015, DARK[0]); for (const [x, r, c] of [[-0.32, 0.12, IRON], [0, 0.09, ['#b8703a', '#a86432']], [0.3, 0.14, IRON]]) { rod(m, [x, 0.2, 0.03], [x, 0.2, 0.07], 0.01, 0.01, IRON, 4); box(m, 0.02, 0.26, 0.012, x, 0.06, 0.06, c[0]); rod(m, [x, -0.07 - r, 0.035], [x, -0.07 - r, 0.085], r, r * 0.85, c, 8); }
  } },
  bread: { n: 'Bread', p: 3, rule: 'surface', x: SURF, b(m) { const B = ['#c8964a', '#b98840', '#d4a458']; blob(m, [0, 0.05, 0], [0.13, 0.06, 0.08], B, { floor: 0, stacks: 3, segs: 7, jitter: 0.05 }); blob(m, [0.1, 0.04, 0.12], [0.07, 0.05, 0.07], B, { floor: 0, stacks: 3, segs: 6, jitter: 0.05 }); for (const x of [-0.05, 0, 0.05]) box(m, 0.012, 0.012, 0.09, x, 0.106, 0, '#e8d4a0', { rot: [0, 0.4, 0] }); } },
  cheese: { n: 'Cheese', p: 4, rule: 'surface', x: SURF, b(m) { post(m, 0, 0, 0, 0.08, 0.13, 0.13, ['#e8c048', '#dcb43e'], 8); prism(m, [[-0.06, 0], [0.06, 0], [0, 0.11]], 0.1, 0.17, ['#f0d060'], 0, 0.1); } },
  hangingMeat: { n: 'Hanging meat', p: 15, rule: 'ceiling', b(m) {
    rod(m, [0, -0.2, 0], [0, 0, 0], 0.008, 0.008, IRON, 3); blob(m, [0, -0.48, 0], [0.13, 0.3, 0.1], ['#a84a40', '#98403a', '#b85a4a'], { stacks: 4, segs: 6, jitter: 0.06 }); rod(m, [0, -0.78, 0], [0, -0.9, 0], 0.025, 0.035, BONE, 5);
    rod(m, [0.3, -0.12, 0], [0.3, 0, 0], 0.008, 0.008, IRON, 3); for (let i = 0; i < 4; i++) blob(m, [0.3 + (i % 2 ? 0.02 : -0.02), -0.17 - i * 0.1, 0], [0.04, 0.055, 0.04], ['#8a3a30', '#7a322a'], { stacks: 2, segs: 5 });
  } },
  herbs: { n: 'Drying herbs', p: 8, rule: 'ceiling', fp: [2, 1], b(m) {
    rod(m, [-0.45, -0.03, 0], [0.45, -0.03, 0], 0.01, 0.01, DARK, 4);
    for (let i = 0; i < 5; i++) { const x = -0.36 + i * 0.18, pal = [DEEP, DRY, PALE, ['#8a6ab0', '#7a5aa0'], DEEP][i]; post(m, x, 0, -0.1, -0.03, 0.012, 0.012, STRAW, 3); for (let j = 0; j < 4; j++) blade(m, x + rr(-0.02, 0.02), -0.1, rr(-0.02, 0.02), -rr(0.2, 0.32), 0.03, rr(0, 0.05), j * 1.6, pal); }
  } },
  sack: { n: 'Sack', p: 6, b(m) { sackAt(m, 0, 0, 0, 1, ['#c8ae7a', '#bda270', '#d2b884']); } },
  sackPile: { n: 'Sack pile', p: 18, b(m) { const S = ['#c8ae7a', '#bda270', '#d2b884']; for (const [x, z] of [[-0.24, -0.1], [0.24, -0.14], [0, 0.22]]) blob(m, [x, 0.14, z], [0.26, 0.16, 0.2], S, { floor: 0, stacks: 3, segs: 6, jitter: 0.06 }); blob(m, [0, 0.4, -0.02], [0.26, 0.15, 0.2], S, { stacks: 3, segs: 6, jitter: 0.06 }); } },
  basket: { n: 'Basket', p: 8, b(m) {
    post(m, 0, 0, 0, 0.22, 0.14, 0.2, STRAW, 9); hoop(m, 0.22, 0.2, 9, 0.016, DARK); for (let i = 0; i < 5; i++) blob(m, [rr(-0.1, 0.1), 0.22, rr(-0.1, 0.1)], [0.05, 0.05, 0.05], [pick(['#c0283a', '#7fae5a', '#d8782a'])], { stacks: 2, segs: 5 });
    for (let i = 0; i < 4; i++) { const a = -0.2 + i / 4 * PI * 0.8, b = -0.2 + (i + 1) / 4 * PI * 0.8 + 0.4; rod(m, [cos(a + 0.2) * 0.2, 0.22 + sin(a + 0.2) * 0.2, 0], [cos(b) * 0.2, 0.22 + sin(b) * 0.2, 0], 0.012, 0.012, DARK, 3); }
  } },
  bottles: { n: 'Bottles', p: 6, rule: 'surface', x: SURF, b(m) { for (const [x, z, c, s] of [[0, 0, '#3f7a45', 1.5], [0.1, 0.06, '#8a4a2a', 1.2], [-0.09, 0.07, '#6f8f86', 1.0], [0.02, -0.1, '#3f5f8a', 1.3]]) bottle(m, x, 0, z, c, s); } },
  // ----- Props: bedroom and hall
  wardrobe: { n: 'Wardrobe', p: 110, fp: [3, 2], b(m) {
    box(m, 1.3, 1.9, 0.6, 0, 1.0, -0.02, WOOD[0]); box(m, 1.4, 0.08, 0.68, 0, 1.99, 0, DARK[0]); box(m, 1.36, 0.06, 0.66, 0, 0.03, 0, DARK[1]);
    for (const s of [-1, 1]) { box(m, 0.6, 1.7, 0.03, s * 0.32, 1.0, 0.29, WOOD[2]); box(m, 0.44, 0.6, 0.015, s * 0.32, 1.42, 0.31, DARK[2]); box(m, 0.44, 0.7, 0.015, s * 0.32, 0.6, 0.31, DARK[2]); box(m, 0.03, 0.14, 0.03, s * 0.07, 1.0, 0.32, BRASS[0]); }
  } },
  mirror: { n: 'Mirror', p: 50, rule: 'wall', b(m) { box(m, 0.4, 0.7, 0.02, 0, 0, 0.012, '#a8c8d4'); box(m, 0.3, 0.05, 0.004, -0.02, 0.14, 0.024, '#d4e6ec', { rot: [0, 0, 0.6] }); for (const y of [-0.37, 0.37]) box(m, 0.48, 0.05, 0.04, 0, y, 0.02, GOLD[0]); for (const x of [-0.22, 0.22]) box(m, 0.05, 0.7, 0.04, x, 0, 0.02, GOLD[1]); box(m, 0.16, 0.1, 0.04, 0, 0.44, 0.02, GOLD[0], { taper: 0.4 }); } },
  washbasin: { n: 'Washstand', p: 45, b(m) {
    legs(m, 0.6, 0.44, 0.72, 0.05); planks(m, 3, 0.7, 0.04, 0.5, 0.74); box(m, 0.56, 0.03, 0.36, 0, 0.3, 0, WOOD[1]);
    post(m, -0.05, 0, 0.76, 0.86, 0.1, 0.2, ['#e8e4dc', '#dcd8d0'], 9); post(m, -0.05, 0, 0.855, 0.86, 0.17, 0.17, WATER, 9);
    post(m, 0.24, -0.1, 0.76, 0.92, 0.06, 0.07, ['#e8e4dc'], 7); post(m, 0.24, -0.1, 0.92, 1.0, 0.04, 0.05, ['#dcd8d0'], 7); box(m, 0.3, 0.2, 0.012, 0, 0.5, 0.25, LINEN[0]);
  } },
  curtains: { n: 'Curtains', p: 35, rule: 'wall', fp: [3, 1], b(m) {
    rod(m, [-0.72, 0.6, 0.08], [0.72, 0.6, 0.08], 0.018, 0.018, BRASS, 5); for (const s of [-1, 1]) { for (let i = 0; i < 4; i++) box(m, 0.09, 1.5, 0.05 + (i % 2) * 0.03, s * (0.66 - i * 0.085), -0.16, 0.08, i % 2 ? '#7a2a3a' : '#8a3444'); box(m, 0.4, 0.05, 0.1, s * 0.52, -0.3, 0.08, GOLD[0]); post(m, s * 0.73, 0.08, 0.57, 0.63, 0.035, 0.035, BRASS, 5); }
  } },
  tapestry: { n: 'Tapestry', p: 80, rule: 'wall', fp: [3, 1], b(m) {
    rod(m, [-0.7, 0.55, 0.04], [0.7, 0.55, 0.04], 0.02, 0.02, DARK, 5); box(m, 1.3, 1.5, 0.016, 0, -0.2, 0.04, '#2f4f7a'); for (const y of [0.5, -0.9]) box(m, 1.3, 0.1, 0.02, 0, y, 0.04, GOLD[0]); for (const x of [-0.62, 0.62]) box(m, 0.06, 1.5, 0.02, x, -0.2, 0.04, GOLD[1]);
    box(m, 0.5, 0.5, 0.02, 0, -0.1, 0.043, GOLD[0], { rot: [0, 0, PI / 4] }); box(m, 0.32, 0.32, 0.024, 0, -0.1, 0.044, '#8a2f3a', { rot: [0, 0, PI / 4] });
    for (const [x, y] of [[-0.4, 0.25], [0.4, 0.25], [-0.4, -0.55], [0.4, -0.55]]) box(m, 0.12, 0.12, 0.02, x, y, 0.043, '#d8d0b8', { rot: [0, 0, PI / 4] });
    for (let i = 0; i < 9; i++) box(m, 0.04, 0.1, 0.012, -0.6 + i * 0.15, -1.0, 0.04, GOLD[1]);
  } },
  throne: { n: 'Throne', p: 400, b(m) {
    box(m, 1.0, 0.14, 0.96, 0, 0.07, 0, STONE[1]); box(m, 0.8, 0.4, 0.7, 0, 0.34, -0.02, DARK[0]); box(m, 0.66, 0.08, 0.6, 0, 0.58, 0.03, '#8a2030');
    box(m, 0.8, 1.5, 0.12, 0, 1.25, -0.36, DARK[1], { taper: 0.8 }); box(m, 0.5, 1.0, 0.03, 0, 1.2, -0.29, '#8a2030', { taper: 0.8 });
    for (const s of [-1, 1]) { box(m, 0.12, 0.3, 0.66, s * 0.4, 0.72, 0, DARK[2]); post(m, s * 0.4, 0.3, 0.87, 0.95, 0.07, 0.07, GOLD, 6); post(m, s * 0.34, -0.36, 2.0, 2.2, 0.05, 0, GOLD, 5); }
    post(m, 0, -0.36, 2.0, 2.06, 0.12, 0.12, GOLD, 6); gem(m, 0, 2.06, -0.36, 0.14, RED);
  } },
  clock: { n: 'Tall clock', p: 150, b(m) {
    box(m, 0.46, 0.2, 0.3, 0, 0.1, 0, DARK[0]); box(m, 0.36, 1.1, 0.24, 0, 0.75, 0, WOOD[0]); box(m, 0.46, 0.46, 0.3, 0, 1.53, 0, DARK[1]); box(m, 0.5, 0.1, 0.34, 0, 1.81, 0, DARK[0], { taper: 0.6 });
    rod(m, [0, 1.53, 0.15], [0, 1.53, 0.165], 0.17, 0.17, ['#f0e8d0'], 10); box(m, 0.015, 0.12, 0.006, 0, 1.58, 0.168, COAL[0]); box(m, 0.09, 0.015, 0.006, 0.04, 1.53, 0.168, COAL[0]);
    box(m, 0.22, 0.8, 0.01, 0, 0.8, 0.122, '#3a2a20'); rod(m, [0, 1.15, 0.135], [0.05, 0.62, 0.135], 0.008, 0.008, BRASS, 3); rod(m, [0.05, 0.6, 0.128], [0.05, 0.6, 0.142], 0.06, 0.06, BRASS, 8);
  } },
  foldingScreen: { n: 'Folding screen', p: 70, fp: [4, 1], b(m) {
    for (let i = 0; i < 3; i++) { const a = i % 2 ? -0.5 : 0.5, x = -0.58 + i * 0.58; box(m, 0.62, 1.7, 0.03, x, 0.9, 0, DARK[i % 3], { rot: [0, a, 0] }); box(m, 0.5, 1.3, 0.036, x, 0.95, 0, LINEN[i % 2], { rot: [0, a, 0] }); box(m, 0.3, 0.3, 0.04, x, 1.1, 0, '#b8483e', { rot: [0, a, PI / 4] }); }
  } },
  // ----- Props: study and magic
  scrolls: { n: 'Scrolls', p: 8, rule: 'surface', x: SURF, b(m) { for (const [x, z, a, l] of [[0, 0, 0.2, 0.3], [0.02, 0.08, -0.1, 0.26], [0.01, 0.04, 0.05, 0.28]]) rod(m, [x - cos(a) * l / 2, z === 0.04 ? 0.085 : 0.03, z - sin(a) * l / 2], [x + cos(a) * l / 2, z === 0.04 ? 0.085 : 0.03, z + sin(a) * l / 2], 0.03, 0.03, LINEN, 6); box(m, 0.03, 0.062, 0.062, 0.05, 0.085, 0.04, RED); } },
  openBook: { n: 'Open book', p: 12, rule: 'surface', x: SURF, b(m) { box(m, 0.4, 0.015, 0.28, 0, 0.008, 0, SPINES[0]); for (const s of [-1, 1]) { box(m, 0.18, 0.03, 0.25, s * 0.095, 0.03, 0, LINEN[0], { rot: [0, 0, -s * 0.12] }); for (let i = 0; i < 5; i++) box(m, 0.13, 0.003, 0.01, s * 0.095, 0.048 + 0.006, -0.08 + i * 0.04, '#4a4540', { rot: [0, 0, -s * 0.12] }); } box(m, 0.02, 0.004, 0.34, 0.03, 0.05, 0.02, RED); } },
  globe: { n: 'Globe', p: 90, fp: [2, 2], b(m) {
    post(m, 0, 0, 0, 0.05, 0.2, 0.16, DARK, 8); post(m, 0, 0, 0.05, 0.7, 0.04, 0.03, DARK, 6); for (let i = 0; i < 6; i++) { const a = -PI / 2 + i / 6 * PI, b = -PI / 2 + (i + 1) / 6 * PI; rod(m, [cos(a) * 0.3, 0.98 + sin(a) * 0.3, 0], [cos(b) * 0.3, 0.98 + sin(b) * 0.3, 0], 0.014, 0.014, BRASS, 4); }
    blob(m, [0, 0.98, 0], [0.26, 0.26, 0.26], ['#3f6f9a', '#4a7aa5', '#3f6f9a', '#6a9a5a'], { stacks: 5, segs: 8, jitter: 0.01 });
  } },
  potions: { n: 'Potions', p: 30, rule: 'surface', x: SURF, b(m) { for (const [x, z, c, s] of [[0, 0, '#c04a8a', 1], [0.12, 0.04, '#4ac08a', 0.8], [-0.1, 0.08, '#4a6ac0', 0.9]]) { blob(m, [x, 0.06 * s, z], [0.06 * s, 0.06 * s, 0.06 * s], [c], { floor: 0, stacks: 3, segs: 6, jitter: 0.02 }); post(m, x, z, 0.1 * s, 0.17 * s, 0.022 * s, 0.022 * s, '#c8d8d4', 5); post(m, x, z, 0.17 * s, 0.2 * s, 0.026 * s, 0.02 * s, HIDE, 5); } } },
  crystalBall: { n: 'Crystal ball', p: 120, rule: 'surface', x: SURF, b(m) { post(m, 0, 0, 0, 0.03, 0.1, 0.08, GOLD, 7); post(m, 0, 0, 0.03, 0.08, 0.04, 0.07, GOLD, 7); blob(m, [0, 0.19, 0], [0.12, 0.12, 0.12], ['#9ad0f0', '#b4e0f8', '#84c0e8', '#c8b4f0'], { stacks: 4, segs: 7, jitter: 0.01 }); } },
  skull: { n: 'Skull', p: 10, rule: 'surface', x: SURF, b(m) { blob(m, [0, 0.12, -0.02], [0.09, 0.09, 0.11], BONE, { stacks: 3, segs: 6, jitter: 0.04 }); box(m, 0.1, 0.07, 0.07, 0, 0.04, 0.05, BONE[1], { taper: 0.85 }); for (const x of [-0.035, 0.035]) box(m, 0.035, 0.035, 0.02, x, 0.11, 0.082, '#2a2624'); box(m, 0.015, 0.025, 0.02, 0, 0.07, 0.085, '#2a2624'); } },
  ritualCircle: { n: 'Ritual circle', p: 60, x: 'flat = true', b(m) {
    const R = '#b83a4a'; for (const r of [0.92, 0.6]) hoop(m, 0.012, r, 16, 0.012, R); for (let i = 0; i < 5; i++) { const a = i / 5 * 2 * PI - PI / 2, b = (i + 2) / 5 * 2 * PI - PI / 2; rod(m, [cos(a) * 0.6, 0.012, sin(a) * 0.6], [cos(b) * 0.6, 0.012, sin(b) * 0.6], 0.01, 0.01, R, 4); candleAt(m, cos(a) * 0.76, 0, sin(a) * 0.76, 0.1); }
  } },
  telescope: { n: 'Telescope', p: 130, fp: [2, 2], b(m) {
    for (let i = 0; i < 3; i++) { const a = i / 3 * 2 * PI + 0.5; rod(m, [cos(a) * 0.36, 0, sin(a) * 0.36], [0, 1.15, 0], 0.025, 0.02, DARK, 5); } post(m, 0, 0, 1.13, 1.22, 0.04, 0.04, BRASS, 6);
    rod(m, [0, 1.05, 0.4], [0, 1.4, -0.15], 0.035, 0.05, BRASS, 8); rod(m, [0, 1.4, -0.15], [0, 1.62, -0.5], 0.06, 0.075, BRASS, 8); rod(m, [0, 1.62, -0.5], [0, 1.64, -0.53], 0.08, 0.08, DARK, 8);
  } },
  // ----- Props: smithy and workshop
  toolRack: { n: 'Tool rack', p: 35, rule: 'wall', fp: [3, 1], b(m) {
    box(m, 1.3, 0.1, 0.03, 0, 0.3, 0.015, DARK[0]); box(m, 1.3, 0.06, 0.03, 0, -0.2, 0.015, DARK[1]);
    for (let i = 0; i < 4; i++) { const x = -0.48 + i * 0.32; rod(m, [x, 0.3, 0.03], [x, 0.3, 0.09], 0.012, 0.012, IRON, 4); rod(m, [x, 0.25, 0.06], [x, -0.4, 0.06], 0.02, 0.018, WOOD, 5); }
    box(m, 0.18, 0.09, 0.09, -0.48, 0.3, 0.06, IRON[0]); box(m, 0.16, 0.14, 0.02, -0.16, 0.33, 0.06, IRON[2], { taper: 0.5 }); box(m, 0.04, 0.3, 0.02, 0.14, 0.38, 0.06, IRON[1]); for (const s of [-1, 1]) rod(m, [0.48, 0.2, 0.06], [0.48 + s * 0.07, 0.5, 0.06], 0.015, 0.008, IRON, 4);
  } },
  bellows: { n: 'Bellows', p: 40, fp: [2, 3], b(m) {
    legs(m, 0.5, 0.9, 0.5, 0.06); box(m, 0.56, 0.05, 1.0, 0, 0.52, 0, DARK[0]); prism(m, [[-0.4, 0.02], [0.4, 0.02], [0.4, 0.1], [-0.4, 0.42]], -0.26, 0.26, ['#7a4a30', '#6b4029'], 0.53, 0);
    box(m, 0.56, 0.04, 0.9, 0, 0.82, 0, WOOD[0], { rot: [0.37, 0, 0] }); rod(m, [0, 0.6, 0.42], [0, 0.6, 0.72], 0.05, 0.025, IRON, 6); rod(m, [0, 1.0, -0.42], [0, 1.1, -0.7], 0.02, 0.02, WOOD, 5);
  } },
  quenchBucket: { n: 'Water bucket', p: 10, b(m) { post(m, 0, 0, 0, 0.34, 0.15, 0.19, WOOD, 9); for (const y of [0.06, 0.26]) post(m, 0, 0, y, y + 0.03, 0.16 + y * 0.12, 0.165 + y * 0.12, IRON[0], 9); post(m, 0, 0, 0.3, 0.305, 0.17, 0.17, WATER, 9); for (let i = 0; i < 4; i++) { const a = i / 4 * PI, b = (i + 1) / 4 * PI; rod(m, [cos(a) * 0.19, 0.34 + sin(a) * 0.16, 0], [cos(b) * 0.19, 0.34 + sin(b) * 0.16, 0], 0.01, 0.01, IRON, 3); } } },
  ingots: { n: 'Ingots', p: 40, rule: 'surface', x: SURF, b(m) { for (const [x, y, z, a, c] of [[-0.07, 0.025, 0, 0, IRON[2]], [0.07, 0.025, 0, 0, IRON[0]], [0, 0.075, 0, 0.3, BRASS[0]], [0.02, 0.025, 0.13, 1.4, IRON[1]]]) box(m, 0.11, 0.05, 0.22, x, y, z, c, { taper: 0.75, rot: [0, a, 0] }); } },
  coalPile: { n: 'Coal pile', p: 8, b(m) { blob(m, [0, 0.12, 0], [0.42, 0.3, 0.4], COAL, { floor: 0, open: true, stacks: 3, segs: 7, jitter: 0.2 }); for (let i = 0; i < 9; i++) box(m, 0.1, 0.08, 0.1, rr(-0.4, 0.4), 0.04, rr(-0.4, 0.4), pick(COAL), { rot: [rr(0, 1), rr(0, 3), 0] }); rod(m, [0.2, 0, 0.42], [0.45, 0.6, 0.1], 0.018, 0.018, WOOD, 4); box(m, 0.18, 0.02, 0.2, 0.16, 0.03, 0.45, IRON[1], { rot: [0.4, 0.6, 0] }); } },
  scaffolding: { n: 'Scaffolding', p: 50, fp: [4, 2], x: 'solids = [box(-1, 1.9, -0.5, 1, 2, 0.5)]', b(m) {
    for (const x of [-0.92, 0.92]) for (const z of [-0.42, 0.42]) post(m, x, z, 0, 2.9, 0.04, 0.035, DARK, 5); planks(m, 4, 2.0, 0.05, 1.0, 1.95); planks(m, 2, 2.0, 0.04, 0.3, 1.0, -0.3);
    for (const z of [-0.42, 0.42]) { rod(m, [-0.92, 0.1, z], [0.92, 1.85, z], 0.025, 0.025, WOOD, 4); rod(m, [-0.92, 2.85, z], [0.92, 2.85, z], 0.025, 0.025, WOOD, 4); } for (const x of [-0.92, 0.92]) for (const y of [1.0, 1.9]) rod(m, [x, y, -0.42], [x, y, 0.42], 0.025, 0.025, WOOD, 4);
    post(m, 0.5, 0.1, 1.975, 2.2, 0.1, 0.12, WOOD, 7);
  } },
  // ----- Props: temple
  pew: { n: 'Pew', p: 45, fp: [4, 1], b(m) { planks(m, 2, 1.9, 0.05, 0.4, 0.45, 0.02, WOOD); box(m, 1.9, 0.5, 0.04, 0, 0.72, -0.2, WOOD[2], { rot: [-0.1, 0, 0] }); for (const x of [-0.95, 0.95]) { box(m, 0.06, 1.0, 0.5, x, 0.5, 0, DARK[0], { taper: 0.8 }); post(m, x, -0.02, 1.0, 1.08, 0.05, 0.03, DARK, 5); } box(m, 1.84, 0.08, 0.04, 0, 0.2, 0.15, DARK[1]); } },
  candelabra: { n: 'Candelabra', p: 55, fp: [2, 2], b(m) {
    post(m, 0, 0, 0, 0.05, 0.18, 0.12, BRASS, 8); post(m, 0, 0, 0.05, 1.3, 0.03, 0.025, BRASS, 6); post(m, 0, 0, 0.6, 0.66, 0.05, 0.05, BRASS, 6);
    for (let i = 0; i < 5; i++) { const a = i / 5 * 2 * PI, x = cos(a) * 0.24, z = sin(a) * 0.24; rod(m, [0, 1.2, 0], [x, 1.3, z], 0.015, 0.015, BRASS, 4); post(m, x, z, 1.3, 1.33, 0.04, 0.045, BRASS, 6); candleAt(m, x, 1.33, z, 0.14); }
    post(m, 0, 0, 1.3, 1.36, 0.04, 0.045, BRASS, 6); candleAt(m, 0, 1.36, 0, 0.18);
  } },
  statue: { n: 'Statue', p: 220, b(m) {
    const S = ['#b8b4a8', '#aca89c', '#c2beb2']; box(m, 0.8, 0.5, 0.8, 0, 0.25, 0, STONE[1]); box(m, 0.9, 0.08, 0.9, 0, 0.54, 0, STONE[2]);
    post(m, 0, 0, 0.58, 1.5, 0.3, 0.2, S, 7); post(m, 0, 0, 1.5, 1.9, 0.2, 0.24, S, 7); post(m, 0, 0, 1.9, 1.98, 0.24, 0.08, S, 7); blob(m, [0, 2.12, 0], [0.14, 0.16, 0.14], S, { stacks: 3, segs: 6, jitter: 0.03 }); post(m, 0, 0, 2.2, 2.34, 0.17, 0.02, S, 7);
    rod(m, [0.22, 1.85, 0], [0.34, 1.45, 0.16], 0.07, 0.055, S, 5); rod(m, [-0.22, 1.85, 0], [-0.3, 1.5, 0.2], 0.07, 0.055, S, 5); rod(m, [-0.3, 0.6, 0.24], [-0.3, 2.5, 0.24], 0.02, 0.02, S, 4); rod(m, [-0.3, 2.5, 0.24], [-0.3, 2.75, 0.24], 0.05, 0, S, 4);
  } },
  offeringBowl: { n: 'Offering bowl', p: 35, b(m) { post(m, 0, 0, 0, 0.5, 0.22, 0.14, STONE, 7); post(m, 0, 0, 0.5, 0.7, 0.14, 0.2, STONE, 7); post(m, 0, 0, 0.7, 0.86, 0.14, 0.36, BRASS, 9); hoop(m, 0.86, 0.36, 9, 0.018, BRASS[1]); for (let i = 0; i < 7; i++) coin(m, rr(-0.15, 0.15), 0.83, rr(-0.15, 0.15), 0.035); blob(m, [0.08, 0.86, 0.04], [0.06, 0.05, 0.06], ['#c0283a'], { stacks: 2, segs: 5 }); } },
  stainedGlass: { n: 'Stained glass', p: 140, rule: 'wall', fp: [2, 1], b(m) {
    const C = ['#c03a3a', '#3a6ac0', '#e0b040', '#3a9a5a', '#8a4ab0']; box(m, 0.9, 1.5, 0.02, 0, 0, 0.01, IRON[0]);
    for (let r = 0; r < 4; r++) for (let c = 0; c < 3; c++) box(m, 0.25, 0.31, 0.012, -0.27 + c * 0.27, -0.52 + r * 0.34, 0.022, C[(r * 2 + c) % 5]);
    prism(m, [[-0.04, 0], [0.04, 0], [0, 0.4]], -0.45, 0.45, IRON[1], 0.75, 0.0); box(m, 0.3, 0.3, 0.014, 0, 0.83, 0.02, C[2], { rot: [0, 0, PI / 4] }); box(m, 1.0, 0.08, 0.06, 0, -0.78, 0.03, STONE[2]);
  } },
  bell: { n: 'Bell', p: 100, rule: 'ceiling', b(m) { box(m, 0.5, 0.1, 0.12, 0, -0.05, 0, DARK[0]); for (const x of [-0.08, 0.08]) rod(m, [x, -0.1, 0], [x * 0.4, -0.24, 0], 0.012, 0.012, IRON, 4); post(m, 0, 0, -0.74, -0.66, 0.3, 0.24, BRASS, 10); post(m, 0, 0, -0.66, -0.34, 0.24, 0.16, BRASS, 10); post(m, 0, 0, -0.34, -0.24, 0.16, 0.06, BRASS, 10); rod(m, [0, -0.5, 0], [0.03, -0.82, 0], 0.012, 0.012, IRON, 4); blob(m, [0.03, -0.84, 0], [0.04, 0.04, 0.04], IRON, { stacks: 2, segs: 5 }); rod(m, [0.03, -0.88, 0], [0.03, -1.5, 0], 0.01, 0.01, STRAW, 3); } },
  // ----- Loot
  coinPouch: { n: 'Coin pouch', p: 50, rule: 'surface', x: LOOT, b(m) { blob(m, [0, 0.07, 0], [0.09, 0.08, 0.09], HIDE, { floor: 0, stacks: 3, segs: 6, jitter: 0.06 }); post(m, 0, 0, 0.13, 0.17, 0.03, 0.06, HIDE, 6); hoop(m, 0.135, 0.035, 5, 0.008, RED); for (const [x, z] of [[0.13, 0.05], [0.1, -0.08], [0.15, -0.02]]) coin(m, x, 0, z); coin(m, 0.13, 0.012, 0.045); } },
  gems: { n: 'Gems', p: 150, rule: 'surface', x: LOOT, b(m) { box(m, 0.34, 0.02, 0.3, 0, 0.01, 0, DARK[0]); for (const [x, z, s, c] of [[0, 0, 0.11, '#c03a4a'], [0.1, 0.05, 0.08, '#3a8ac0'], [-0.08, 0.07, 0.07, '#3ab06a'], [0.03, -0.1, 0.06, '#b04ac0'], [-0.1, -0.05, 0.05, '#e0c040']]) gem(m, x, 0.02, z, s, [c]); } },
  goblet: { n: 'Goblet', p: 60, rule: 'surface', x: LOOT, b(m) { post(m, 0, 0, 0, 0.015, 0.05, 0.045, GOLD, 7); post(m, 0, 0, 0.015, 0.1, 0.012, 0.015, GOLD, 5); post(m, 0, 0, 0.1, 0.2, 0.03, 0.055, GOLD, 7); post(m, 0, 0, 0.19, 0.195, 0.045, 0.045, '#7a2030', 7); for (let i = 0; i < 3; i++) box(m, 0.015, 0.015, 0.015, cos(i * 2.1) * 0.045, 0.15, sin(i * 2.1) * 0.045, i % 2 ? RED : BLUE); } },
  crown: { n: 'Crown', p: 300, rule: 'surface', x: LOOT, b(m) { post(m, 0, 0, 0, 0.06, 0.1, 0.105, GOLD, 8); post(m, 0, 0, 0.005, 0.05, 0.085, 0.085, '#7a2030', 8); for (let i = 0; i < 8; i++) { const a = (i + 0.5) / 8 * 2 * PI; rod(m, [cos(a) * 0.1, 0.06, sin(a) * 0.1], [cos(a) * 0.11, 0.13, sin(a) * 0.11], 0.025, 0, GOLD, 4); if (i % 2) box(m, 0.022, 0.022, 0.022, cos(a) * 0.107, 0.03, sin(a) * 0.107, i % 4 === 1 ? RED : BLUE, { rot: [0, -a, PI / 4] }); } } },
  treasureMap: { n: 'Map', p: 40, rule: 'surface', x: LOOT, b(m) { box(m, 0.42, 0.006, 0.3, 0, 0.004, 0, '#e0d0a0'); for (const z of [-0.15, 0.15]) rod(m, [-0.21, 0.016, z], [0.21, 0.016, z], 0.016, 0.016, ['#d4c494', '#c8b888'], 5); for (let i = 0; i < 5; i++) box(m, 0.04, 0.002, 0.012, -0.12 + i * 0.05, 0.009, -0.06 + (i % 2) * 0.05 + i * 0.012, '#5a4a3a', { rot: [0, 0.4, 0] }); box(m, 0.05, 0.003, 0.012, 0.14, 0.009, 0.06, RED, { rot: [0, PI / 4, 0] }); box(m, 0.05, 0.003, 0.012, 0.14, 0.009, 0.06, RED, { rot: [0, -PI / 4, 0] }); } },
  keys: { n: 'Keys', p: 20, rule: 'surface', x: LOOT, b(m) { hoop(m, 0.01, 0.06, 8, 0.008, IRON); for (const [a, c] of [[0.3, BRASS], [1.2, IRON], [2.0, BRASS]]) { const x = cos(a) * 0.06, z = sin(a) * 0.06, e = [cos(a) * 0.2, 0.01, sin(a) * 0.2]; rod(m, [x, 0.01, z], e, 0.007, 0.007, c, 4); box(m, 0.03, 0.01, 0.014, e[0], 0.01, e[2], c[0], { rot: [0, -a + PI / 2, 0] }); hoop(m, 0.01, 0.018, 5, 0.005, c, x * 1.25, z * 1.25); } } },
};

const KITS = { plants: [PLANTS, 'Plants', '#4a8a42'], stations: [STATIONS, 'Stations', '#7d5c36'], props: [PROPS, 'Props', '#7a5232'] };

if (process.argv.includes('--rows')) {
  const { readFileSync } = await import('node:fs');
  for (const [kit, [models, group, color]] of Object.entries(KITS)) for (const [id, d] of Object.entries(models)) {
    const b = readFileSync(new URL(`../assets/props/${kit}/${id}.glb`, import.meta.url)), g = JSON.parse(b.subarray(20, 20 + b.readUInt32LE(12)));
    const a = g.accessors[g.meshes[0].primitives[0].attributes.POSITION], rule = d.rule ?? 'floor';
    const cells = k => max(1, ceil(max(-a.min[k], a.max[k]) * 4 - 0.1));
    const [w, dep] = d.fp ?? (rule === 'wall' ? [cells(0), 1] : [cells(0), cells(2)]);
    const h = +(rule === 'ceiling' ? -a.min[1] : rule === 'wall' ? a.max[1] - a.min[1] : a.max[1]).toFixed(2);
    const more = [`model = "${kit}/${id}"`, /theme = /.test(d.x ?? '') ? '' : `theme = "${d.g ?? group}"`, d.x ?? ''].filter(Boolean).join(', ');
    console.log(`\t\t"${id}": d(${JSON.stringify(d.n)}, "${rule}", ${w}, ${dep}, ${h}, ${d.p}, "${color}", {${more}}),`);
  }
} else for (const [kit, [models]] of Object.entries(KITS)) writeKit(kit, Object.fromEntries(Object.entries(models).map(([id, d]) => [id, d.b])));
