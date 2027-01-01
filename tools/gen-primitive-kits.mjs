// The Ruin, Town and Yard pieces, under the piece rule: a piece is made of boxes (6 sides, 12 triangles) and
// 8-sided cylinders (16 triangles, 28 with both ends) and nothing else, like Valheim's build pieces. How many
// it may have goes by its size, so small things don't pack detail into a few pixels:
//   longest side under 0.5 m: 40 triangles, up to 2 m: 120, above: 240. No part is thinner than 5 cm:
//   finer detail belongs in the texture. tests/run.gd checks the triangles of every piece (PieceRule).
// Run: node tools/gen-primitive-kits.mjs && node tools/texture-props.mjs && python3 tools/cull-hidden.py assets/props && node tools/gen-prop-table.mjs
// node tools/gen-primitive-kits.mjs --rows prints the catalog rows for core/builder_catalog.gd.
import { readFileSync } from 'node:fs';
import { box as rawBox, rod as rawRod, writeKit, WOOD, DARK, STONE, IRON, BRASS, LINEN } from './gen-furniture.mjs';

const { PI, sin, cos, ceil, max, min, hypot } = Math;
const THIN = 0.05, TEAL = '#3ad0b0', WATER = '#3a9c86', GOLD = ['#e0b040', '#d4a436', '#c89a30'], ROPE = '#a08254', RED = '#a83232', PAD = '#4f8a3e';
const limit = size => size < 0.5 ? 40 : size <= 2 ? 120 : 240;

let thinnest = 9;
function box(m, w, h, d, x, y, z, hex, more) {
  thinnest = min(thinnest, w, h, d);
  rawBox(m, w, h, d, x, y, z, hex, more);
}
// An 8-sided cylinder from a to b.
function cyl(m, a, b, r0, r1, hex) {
  thinnest = min(thinnest, 2 * r0, 2 * r1, hypot(...a.map((v, i) => v - b[i])));
  rawRod(m, a, b, r0, r1, hex, 8);
}
const post = (m, x, z, y0, y1, r0, r1, hex) => cyl(m, [x, y0, z], [x, y1, z], r0, r1, hex);

// Two piers and a curve of straight stones between them, stepping round a half circle. inner: half the way through,
// thick: of the ring, top: of the whole arch.
function arch(m, inner, thick, top, deep, stones, pal) {
  const spring = top - inner - thick, mid = inner + thick / 2, long = 2 * (inner + thick) * sin(PI / stones / 2);
  for (const s of [-1, 1]) box(m, thick, spring, deep, s * mid, spring / 2, 0, pal[0]);
  for (let i = 0; i < stones; i++) {
    const a = (i + 0.5) / stones * PI;
    box(m, long, thick, deep * (i % 2 ? 0.94 : 1), cos(a) * mid, spring + sin(a) * mid, 0, pal[(i + 1) % pal.length], { rot: [0, 0, a - PI / 2] });
  }
  return [`box(${-inner - thick}, 0, ${-deep / 2}, ${-inner}, ${top}, ${deep / 2})`, `box(${inner}, 0, ${-deep / 2}, ${inner + thick}, ${top}, ${deep / 2})`,
    `box(${-inner}, ${+(spring + inner * 0.7).toFixed(2)}, ${-deep / 2}, ${inner}, ${top}, ${deep / 2})`];
}

// n: name in the menu, p: price, g: group in the Furnish palette, c: colour of its button, x: more catalog fields
const RUIN = {
  'ruin-arch': { id: 'ruinArch', n: 'Ruin arch', p: 90, g: 'Building parts', solids: () => arch({ face() { } }, 1.05, 0.8, 3.35, 1, 7, STONE),
    b(m) { arch(m, 1.05, 0.8, 3.35, 1, 7, STONE); } },
  'ruin-column': { id: 'ruinColumn', n: 'Ruin column', p: 40, g: 'Building parts', b(m) {
    box(m, 0.9, 0.25, 0.9, 0, 0.125, 0, STONE[1]); post(m, 0, 0, 0.25, 2.75, 0.33, 0.29, STONE); box(m, 0.8, 0.29, 0.8, 0, 2.895, 0, STONE[2]);
  } },
  'ruin-column-broken': { id: 'ruinColumnBroken', n: 'Fallen column', p: 15, g: 'Building parts', b(m) {
    box(m, 0.9, 0.25, 0.9, -0.5, 0.125, 0, STONE[1]); post(m, -0.5, 0, 0.25, 1.24, 0.33, 0.31, STONE);
    cyl(m, [0.2, 0.3, -0.35], [0.95, 0.3, 0.3], 0.3, 0.29, STONE);
  } },
  'ruin-dais': { id: 'ruinDais', n: 'Stone dais', p: 80, g: 'Temple & tomb', b(m) {
    box(m, 3.9, 0.22, 3.9, 0, 0.11, 0, STONE[1], { taper: 0.97 }); box(m, 3.2, 0.22, 3.2, 0, 0.33, 0, STONE[0], { taper: 0.97 });
  } },
  'ruin-pedestal': { id: 'ruinPedestal', n: 'Pedestal', p: 30, g: 'Temple & tomb', b(m) {
    box(m, 0.9, 0.15, 0.9, 0, 0.075, 0, STONE[1]); box(m, 0.6, 0.66, 0.6, 0, 0.48, 0, STONE[0], { taper: 0.9 }); box(m, 0.8, 0.15, 0.8, 0, 0.885, 0, STONE[2]);
  } },
  'ruin-teal-pool': { id: 'ruinTealPool', n: 'Glowing pool', p: 120, g: 'Temple & tomb', c: WATER, glow: [0.02, 0.1, 0.08], b(m) {
    post(m, 0, 0, 0, 0.2, 1.45, 1.4, STONE); post(m, 0, 0, 0.15, 0.21, 1.15, 1.15, TEAL);
  } },
  artifact: { id: 'ruinArtifact', n: 'Glowing artifact', p: 900, g: 'Loot & books', rule: 'surface', c: '#58c8a8', theme: 'Loot', x: 'pickupable = true', glow: [0.05, 0.3, 0.24], b(m) {
    box(m, 0.22, 0.08, 0.22, 0, 0.04, 0, BRASS[0]); box(m, 0.16, 0.28, 0.16, 0, 0.22, 0, TEAL, { rot: [0, 0.6, 0], taper: 1.25 });
    box(m, 0.2, 0.22, 0.2, 0, 0.47, 0, TEAL, { rot: [0, 0.6, 0], taper: 0.25 });
  } },
  'gold-small': { id: 'goldPile', n: 'Gold pile', p: 600, g: 'Loot & books', c: GOLD[2], theme: 'Loot', b(m) {
    box(m, 1.7, 0.2, 1.6, 0, 0.1, 0, GOLD[1], { taper: 0.8 }); box(m, 1.15, 0.2, 1.1, 0.05, 0.3, 0, GOLD[0], { taper: 0.75, rot: [0, 0.4, 0] });
    box(m, 0.6, 0.17, 0.55, 0, 0.485, 0.05, GOLD[1], { taper: 0.6, rot: [0, 0.9, 0] });
    for (const [x, z, a] of [[0.7, 0.55, 0.3], [-0.65, -0.5, 1.1], [-0.6, 0.6, 2]]) box(m, 0.3, 0.1, 0.14, x, 0.05, z, GOLD[0], { taper: 0.8, rot: [0, a, 0] });
  } },
  'gold-large': { id: 'goldHoard', n: 'Gold hoard', p: 2000, g: 'Loot & books', c: GOLD[2], theme: 'Loot', b(m) {
    let y = 0;
    for (const [w, h, a] of [[3.8, 0.3, 0], [3.0, 0.3, 0.35], [2.2, 0.28, 0.8], [1.4, 0.27, 0.2], [0.7, 0.22, 1.0]]) {
      box(m, w, h, w * 0.95, 0, y + h / 2, 0, GOLD[(y * 10 | 0) % 3], { taper: 0.78, rot: [0, a, 0] }); y += h;
    }
    box(m, 0.7, 0.45, 0.5, 1.2, 0.5, 0.9, WOOD[0], { rot: [0.2, 0.5, 0.1] }); box(m, 0.74, 0.12, 0.54, 1.2, 0.78, 0.9, DARK[0], { rot: [0.2, 0.5, 0.1] });
    for (const [x, z, a] of [[1.7, -1.5, 0.3], [-1.6, 1.6, 1.1], [-1.7, -1.4, 2], [1.75, 0.2, 0.7]]) box(m, 0.3, 0.1, 0.14, x, 0.05, z, GOLD[0], { taper: 0.8, rot: [0, a, 0] });
  } },
  grapple: { id: 'grappleHook', n: 'Grappling hook', p: 60, g: 'Work', c: '#6b7078', theme: 'Props', b(m) {
    cyl(m, [-0.5, 0.04, 0], [0.35, 0.5, 0], 0.03, 0.03, IRON);
    for (let i = 0; i < 3; i++) {
      const a = i / 3 * 2 * PI, u = [0, cos(a), sin(a)];
      box(m, 0.06, 0.3, 0.06, 0.45, 0.56 + u[1] * 0.13, u[2] * 0.13, IRON[i], { rot: [a + PI / 2 - PI / 2, 0, -1.0] });
      box(m, 0.06, 0.16, 0.06, 0.32, 0.56 + u[1] * 0.22, u[2] * 0.22, IRON[(i + 1) % 3], { rot: [a, 0, 0.9] });
    }
  } },
  'rope-coil': { id: 'ropeCoil', n: 'Rope coil', p: 12, g: 'Work', c: ROPE, theme: 'Props', b(m) {
    post(m, 0, 0, 0, 0.12, 0.46, 0.46, ROPE); post(m, 0, 0, 0.12, 0.24, 0.42, 0.42, '#957848'); post(m, 0, 0, 0.24, 0.3, 0.2, 0.2, '#6a5434');
    box(m, 0.45, 0.07, 0.07, 0.55, 0.035, 0.2, ROPE, { rot: [0, 0.4, 0] });
  } },
};

const TOWN = {
  fence: { id: 'townFence', n: 'Plank fence', p: 20, g: 'Farm & street', c: WOOD[0], b(m) {
    for (const z of [-1.4, 0, 1.4]) box(m, 0.14, 1.3, 0.14, 0, 0.65, z, DARK[0]);
    for (const y of [0.4, 0.95]) box(m, 0.06, 0.14, 2.95, 0.08, y, 0, WOOD[1]);
    for (let i = 0; i < 5; i++) box(m, 0.05, 1.05 + (i % 2) * 0.1, 0.22, 0.13, 0.55 + (i % 2) * 0.05, -1.05 + i * 0.525, WOOD[i % 3], { rot: [(i % 3 - 1) * 0.03, 0, 0] });
  } },
  'stone-fence': { id: 'townStoneFence', n: 'Stone fence', p: 35, g: 'Farm & street', b(m) {
    for (let i = 0; i < 5; i++) box(m, 0.7 + (i % 2) * 0.1, 0.62, 0.88, 0, 0.31, -1.8 + i * 0.9, STONE[i % 3], { taper: 0.92 });
    for (let i = 0; i < 4; i++) box(m, 0.55, 0.26, 1.05, (i % 2 - 0.5) * 0.06, 0.75, -1.6 + i * 1.07, STONE[(i + 1) % 3], { taper: 0.9, rot: [0, (i % 2 - 0.5) * 0.08, 0] });
  } },
  goods: { id: 'townGoods', n: 'Market goods', p: 50, g: 'Farm & street', c: WOOD[0], b(m) {
    box(m, 0.7, 0.6, 0.7, -0.6, 0.3, 0, WOOD[0]); box(m, 0.45, 0.38, 0.45, -0.55, 0.79, 0.05, WOOD[2], { rot: [0, 0.4, 0] });
    post(m, 0.2, -0.05, 0, 0.75, 0.27, 0.27, DARK);
    box(m, 0.5, 0.4, 0.4, 0.7, 0.2, 0.1, LINEN[1], { taper: 0.7 }); box(m, 0.45, 0.3, 0.38, 0.68, 0.52, 0.08, LINEN[0], { taper: 0.7, rot: [0, 0.5, 0.12] });
  } },
  'long-crate': { id: 'townLongCrate', n: 'Long crate', p: 20, g: 'Beds & storage', c: WOOD[0], b(m) {
    for (const x of [-0.7, 0.7]) box(m, 0.12, 0.08, 0.9, x, 0.04, 0, DARK[0]);
    box(m, 1.9, 0.55, 0.85, 0, 0.355, 0, WOOD[0]); box(m, 1.96, 0.09, 0.91, 0, 0.675, 0, WOOD[2]);
    for (const x of [-0.6, 0.6]) box(m, 0.08, 0.6, 0.89, x, 0.36, 0, IRON[0]);
  } },
  lumber: { id: 'townLumber', n: 'Lumber pile', p: 25, g: 'Farm & street', c: WOOD[0], b(m) {
    for (const x of [-1.1, 1.1]) box(m, 0.16, 0.12, 1.8, x, 0.06, 0, DARK[0]);
    const r = 0.29;
    for (const [z, y] of [[-0.6, 0], [0, 0], [0.6, 0], [-0.3, 1], [0.3, 1], [0, 2]]) cyl(m, [-1.7, 0.12 + r + y * r * 1.72, z], [1.7, 0.12 + r + y * r * 1.72, z], r, r - 0.02, y % 2 ? WOOD : DARK);
  } },
  stones: { id: 'townStones', n: 'Cut stones', p: 20, g: 'Farm & street', b(m) {
    for (const [x, y, z, a] of [[-0.55, 0, -0.3, 0], [0.5, 0, -0.35, 0.1], [0, 0, 0.55, -0.1], [-0.25, 1, -0.2, 0.3], [0.4, 1, 0.3, -0.2], [0, 2, 0, 0.5]])
      box(m, 0.9, 0.46, 0.7, x, 0.23 + y * 0.46, z, STONE[(x * 10 + y + 30 | 0) % 3], { rot: [0, a, 0] });
  } },
  'rock-a': { id: 'townRockA', n: 'Round rock', p: 15, g: 'Building parts', b(m) {
    box(m, 2.7, 1.0, 2.6, 0, 0.5, 0, STONE[1], { taper: 0.75, rot: [0, 0.3, 0] }); box(m, 1.9, 0.6, 1.8, 0.1, 1.25, -0.05, STONE[0], { taper: 0.6, rot: [0.05, 0.9, 0.04] });
  } },
  'rock-b': { id: 'townRockB', n: 'Long rock', p: 20, g: 'Building parts', b(m) {
    box(m, 4.2, 0.9, 3.0, 0, 0.45, 0, STONE[1], { taper: 0.8, rot: [0, 0.15, 0] }); box(m, 2.8, 0.55, 2.0, -0.4, 1.15, 0.1, STONE[2], { taper: 0.7, rot: [0, 0.5, 0.03] });
    box(m, 1.4, 0.4, 1.1, 0.5, 1.55, -0.2, STONE[0], { taper: 0.55, rot: [0.04, 1.0, 0] });
  } },
  'rock-c': { id: 'townRockC', n: 'Small rock', p: 8, g: 'Building parts', b(m) {
    box(m, 1.8, 0.7, 1.7, 0, 0.35, 0, STONE[2], { taper: 0.75, rot: [0, 0.5, 0] }); box(m, 1.1, 0.45, 1.0, -0.1, 0.9, 0.05, STONE[1], { taper: 0.55, rot: [0.05, 1.2, 0] });
  } },
  'lily-pad': { id: 'townLilyPad', n: 'Lily pad', p: 3, g: 'Plants', c: PAD, x: 'flat = true', b(m) {
    post(m, 0, 0, 0, 0.05, 0.68, 0.7, PAD); box(m, 0.14, 0.08, 0.14, 0.2, 0.09, 0.15, '#f0d8e0', { taper: 0.5, rot: [0, 0.5, 0] });
  } },
  tent: { id: 'townTent', n: 'Tent', p: 60, g: 'Farm & street', c: '#b89a6a', b(m) {
    const slope = hypot(1.45, 3.0), a = Math.atan2(1.45, 3.0);
    for (const s of [-1, 1]) box(m, 0.05, slope, 2.8, s * 0.725, 1.5, 0, LINEN[s > 0 ? 0 : 1], { rot: [0, 0, s * a] });
    box(m, 0.1, 0.1, 3.0, 0, 3.02, 0, DARK[0]);
    for (const z of [-1.42, 1.42]) box(m, 0.1, 3.0, 0.1, 0, 1.5, z, DARK[1]);
    for (const s of [-1, 1]) for (const z of [-1.3, 1.3]) box(m, 0.07, 0.25, 0.07, s * 1.45, 0.1, z, WOOD[0], { rot: [0, 0, -s * 0.4] });
  } },
  'town-wall': { id: 'townWall', n: 'Town wall', p: 250, g: 'Building parts', b(m) {
    box(m, 10, 0.5, 1.9, 0, 0.25, -0.6, STONE[1]); box(m, 10, 4.1, 1.5, 0, 2.55, -0.6, STONE[0]);
    for (let i = 0; i < 5; i++) box(m, 1.1, 0.9, 0.5, -4.45 + i * 2.225, 5.05, -1.1, STONE[i % 3]);
    box(m, 10, 0.2, 2.2, 0, 3.5, 1.05, WOOD[0]);
    for (const x of [-4.5, 0, 4.5]) { box(m, 0.25, 3.4, 0.25, x, 1.7, 1.95, DARK[0]); box(m, 0.18, 1.0, 0.18, x, 4.1, 2.05, DARK[1]); }
    box(m, 10, 0.12, 0.12, 0, 4.55, 2.05, WOOD[2]);
  } },
  wheelbarrow: { id: 'townWheelbarrow', n: 'Wheelbarrow', p: 30, g: 'Farm & street', c: WOOD[0], b(m) {
    box(m, 0.75, 0.32, 1.1, 0, 0.58, 0.1, WOOD[0], { taper: 1.3 });
    cyl(m, [-0.06, 0.26, -0.78], [0.06, 0.26, -0.78], 0.26, 0.26, DARK);
    for (const s of [-1, 1]) {
      box(m, 0.07, 0.07, 2.3, s * 0.34, 0.45, 0.1, DARK[0], { rot: [0.13, s * 0.09, 0] }); box(m, 0.07, 0.42, 0.07, s * 0.36, 0.21, 0.75, DARK[1]);
    }
  } },
};

const YARD = {
  'stone-arch': { id: 'stoneArch', n: 'Castle arch', p: 350, g: 'Building parts', solids: () => arch({ face() { } }, 3.2, 0.8, 9, 1.2, 9, STONE),
    b(m) { arch(m, 3.2, 0.8, 9, 1.2, 9, STONE); } },
  'timber-tower': { id: 'timberTower', n: 'Timber tower', p: 900, g: 'Building parts', c: '#6f4a2c',
    solids: () => ['box(-3.2, 0, -3.2, 3.2, 12, 3.2)', 'box(-3.8, 11.9, -3.8, 3.8, 12.2, 3.8)'], b(m) {
      box(m, 6.3, 12, 6.3, 0, 6, 0, WOOD[0]);
      for (const x of [-1, 1]) for (const z of [-1, 1]) box(m, 0.4, 12, 0.4, x * 3.05, 6, z * 3.05, DARK[0]);
      for (const y of [4, 8]) for (const s of [-1, 1]) { box(m, 6.5, 0.3, 0.2, 0, y, s * 3.2, DARK[1]); box(m, 0.2, 0.3, 6.5, s * 3.2, y, 0, DARK[2]); }
      box(m, 7.6, 0.3, 7.6, 0, 12.05, 0, WOOD[2]);
      for (const x of [-1, 1]) for (const z of [-1, 1]) box(m, 0.3, 2.2, 0.3, x * 3.5, 13.3, z * 3.5, DARK[0]);
      const a = Math.atan2(0.8, 4.0), slope = hypot(0.8, 4.0);
      for (const s of [-1, 1]) box(m, slope, 0.12, 7.8, s * 2.0, 14.8, 0, DARK[1], { rot: [0, 0, -s * a] });
    } },
  'target-tree': { id: 'targetTree', n: 'Target tree', p: 60, g: 'Farm & street', c: '#6f4a2c', b(m) {
    box(m, 0.22, 3.1, 0.22, 0, 1.55, 0, DARK[0]); box(m, 2.3, 0.12, 0.12, 0, 2.2, 0, WOOD[0]); box(m, 1.5, 0.12, 0.12, 0, 1.2, 0, WOOD[1]);
    for (const [x, y] of [[-1.0, 2.2], [1.0, 2.2], [0, 2.85], [-0.65, 1.2], [0.65, 1.2]]) {
      cyl(m, [x, y, 0.06], [x, y, 0.12], 0.3, 0.3, LINEN); box(m, 0.14, 0.14, 0.05, x, y, 0.135, RED);
    }
  } },
};

const KITS = { ruin: [RUIN, 'Ruin', '#8a8568'], town: [TOWN, 'Town', '#77746c'], training: [YARD, 'Yard', '#77746c'] };

if (process.argv.includes('--rows')) {
  for (const [kit, [models, theme, color]] of Object.entries(KITS)) for (const [file, d] of Object.entries(models)) {
    const b = readFileSync(new URL(`../assets/props/${kit}/${file}.glb`, import.meta.url)), g = JSON.parse(b.subarray(20, 20 + b.readUInt32LE(12)));
    const a = g.accessors[g.meshes[0].primitives[0].attributes.POSITION], cells = k => max(1, ceil(max(-a.min[k], a.max[k]) * 4 - 0.1));
    const more = [`model = "${kit}/${file}"`, `theme = "${d.theme ?? theme}"`, d.x, d.solids ? `solids = [${d.solids().join(', ')}]` : '', `group = "${d.g}"`].filter(Boolean).join(', ');
    console.log(`\t\t"${d.id}": d(${JSON.stringify(d.n)}, "${d.rule ?? 'floor'}", ${cells(0)}, ${cells(2)}, ${+a.max[1].toFixed(2)}, ${d.p}, "${d.c ?? color}", {${more}}),`);
  }
} else for (const [kit, [models]] of Object.entries(KITS)) {
  const only = process.argv[2] ?? '';
  writeKit(kit, Object.fromEntries(Object.entries(models).filter(([file]) => file.includes(only)).map(([file, d]) => [file, m => {
    thinnest = 9; d.b(m); m.glow = d.glow;
    const lo = [9, 9, 9].map(() => 9e9), hi = lo.map(() => -9e9);
    m.pos.forEach((v, i) => { lo[i % 3] = min(lo[i % 3], v); hi[i % 3] = max(hi[i % 3], v); });
    const size = max(...hi.map((v, k) => v - lo[k]));
    if (m.tris > limit(size)) throw new Error(`${kit}/${file}: ${m.tris} triangles, at most ${limit(size)} at ${size.toFixed(2)} m`);
    if (thinnest < THIN - 1e-6) throw new Error(`${kit}/${file}: a part is ${thinnest.toFixed(3)} m thin, at least ${THIN}`);
  }])));
}
