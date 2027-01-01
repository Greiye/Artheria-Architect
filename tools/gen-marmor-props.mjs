// The Armory, Smithy and Market furniture, and the treasure chest, modelled in Marmor (https://github.com/AndreaDev3D/Marmor, GPL-3.0; a tool
// run here, none of it is in the game). tools/marmor/*.marmor are the models, each a set of named parts; this puts
// them together into furniture: vertex colours from their materials, one mesh, origin at the floor centre or the
// wall face, +Z front. New models are plain boxes only, at most 20 of them (MOST).
// Run (a name after it makes only those): node tools/gen-marmor-props.mjs && node tools/texture-props.mjs && python3 tools/cull-hidden.py assets/props && node tools/gen-prop-table.mjs
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { writeGlb } from './write-glb.mjs';

const MARMOR = process.env.MARMOR?.split(' ') ?? ['npx', '-y', 'marmor-3d@0.8.0'];
const HANG = 0.045;  // from the wall to the middle of what hangs there

// name: parts as [model, [x, y, z], [rx, ry, rz] in degrees]
const hook = (x, y) => ['hook', [x, y, 0]];
const PROPS = {
  'armory/armory-longsword': [['longsword', [0, 0.38, HANG], [0, 0, 180]], hook(-0.045, 0.245), hook(0.045, 0.245)],
  'armory/armory-foil': [['foil', [0, 0.35, HANG], [0, 0, 180]], hook(-0.045, 0.26), hook(0.045, 0.26)],
  'armory/armory-daggers': [['dagger', [-0.1, -0.08, HANG], [0, 0, -40]], ['dagger', [0.1, -0.08, HANG + 0.02], [0, 0, 40]], hook(0, -0.03), hook(-0.17, -0.12), hook(0.17, -0.12)],
  'armory/armory-spear': [['spear', [0, 0, HANG], [0, 0, -90]], hook(-0.5, -0.02), hook(0.5, -0.02)],
  'armory/armory-axe': [['axe', [0, -0.25, HANG]], hook(-0.028, 0.13), hook(0.05, 0.1)],
  'armory/armory-staff': [['staff', [0, -0.25, HANG]], hook(-0.03, 0.33), hook(0.03, 0.33), hook(0.03, -0.45)],
  'armory/armory-shield': [['shield', [0, 0, 0.05]], hook(0, 0.2)],
  'armory/armory-bow': [['bow', [0.05, 0, HANG]], hook(0.055, 0.12), hook(0.055, -0.15)],
  'armory/armory-warhammer': [['warhammer', [0, -0.2, 0.125]], ['hook', [-0.05, 0.38, 0], [0, 0, 0], 1.7], ['hook', [0.05, 0.38, 0], [0, 0, 0], 1.7]],
  'armory/armory-rack': [['weapon-rack', [0, 0, 0]], ['spear', [-0.52, 1.02, 0.02]], ['longsword', [-0.26, 1.1, 0.02], [0, 0, 180]], ['staff', [0, 0.79, 0.02]],
    ['axe', [0.26, 0.76, 0.02], [0, 0, 0]], ['warhammer', [0.52, 0.84, 0.03], [0, 90, 0]]],
  'armory/armory-armor-rack': [['armor-rack', [0, 0, 0]], ['plate-armor', [-0.48, 0.1, 0]], ['stand-head', [0.48, 0.1, 0]], ['leather-armor', [0.48, 0.1, 0]], ['helmet', [0.48, 0.1, 0]]],
  'armory/armory-plate': [['armor-stand', [0, 0.05, 0]], ['plate-armor', [0, 0.05, 0]]],
  'armory/armory-mace': [['mace', [0, -0.2, 0.105]], ['hook', [-0.03, 0.2, 0], [0, 0, 0], 1.5], ['hook', [0.03, 0.2, 0], [0, 0, 0], 1.5]],
  'armory/armory-halberd': [['halberd', [-0.57, 0, HANG], [0, 0, -90]], hook(-0.8, -0.022), hook(0.35, -0.022)],
  'armory/armory-crossbow': [['crossbow', [0, -0.1, HANG + 0.02]], hook(-0.15, 0.272), hook(0.15, 0.272)],
  'armory/armory-pistol': [['pistol', [0.1, 0, HANG], [0, 0, 90]], hook(-0.1, -0.024), hook(0.05, -0.024)],
  'armory/armory-hammer': [['hammer', [0, -0.1, HANG]], hook(-0.03, 0.1), hook(0.03, 0.1)],
  'armory/armory-round-shield': [['round-shield', [0, 0, 0.05]], hook(0, 0.2)],
  'armory/armory-kite-shield': [['kite-shield', [0, 0.1, 0.05]], hook(0, 0.3)],
  'armory/armory-leather': [['armor-stand', [0, 0.05, 0]], ['stand-head', [0, 0.05, 0]], ['leather-armor', [0, 0.05, 0]], ['helmet', [0, 0.05, 0]]],
  'armory/armory-helmet': [['helmet', [0, -1.6, 0]]],
  'smithy/smithy-forge': [['forge', [0, 0, 0]]],
  'smithy/smithy-anvil': [['anvil', [0, 0, 0]]],
  'temple/temple-chest': [['treasure-chest', [0, 0, 0]]],
  'market/market-tankard': [['tankard', [0, 0, 0]]],
  'market/market-fire-basket': [['fire-basket', [0, 0, 0]]],
  'market/market-sign': [['armaments-sign', [0, 0, 0]]],
  'market/market-stall': [['market-stall', [0, 0, 0]]],
  'market/market-hourglass': [['hourglass', [0, 0, 0]]],
  'market/market-copper-still': [['copper-still', [0, 0, 0]]],
  'water/water-well': [['water-well', [0, 0, 0]]],
  'salt/salt-pan': [['salt-pan', [0, 0, 0]]],
};
// Like Valheim's pieces: a prop is a few plain boxes of 12 triangles. Those made before the rule may stay.
const MOST = 240, BEFORE = /armory-|smithy-(anvil|bellows|grinder)|temple-(altar|brazier|chest|statue)|market-(bottles|fire-basket|sign|stall|tankard)$/;

const work = mkdtempSync(tmpdir() + '/marmor-'), models = new Map();
const add = (a, b) => a.map((v, i) => v + b[i]);
const spin = ([x, y, z], [a, b, c, w]) => {  // by a quaternion
  const t = [2 * (b * z - c * y), 2 * (c * x - a * z), 2 * (a * y - b * x)];
  return [x + w * t[0] + b * t[2] - c * t[1], y + w * t[1] + c * t[0] - a * t[2], z + w * t[2] + a * t[1] - b * t[0]];
};
const turn = ([x, y, z], degrees) => {
  const [a, b, c] = degrees.map(d => d * Math.PI / 180), { sin, cos } = Math;
  [x, y] = [x * cos(c) - y * sin(c), x * sin(c) + y * cos(c)];
  [y, z] = [y * cos(a) - z * sin(a), y * sin(a) + z * cos(a)];
  return [x * cos(b) + z * sin(b), y, -x * sin(b) + z * cos(b)];
};

// The triangles of a model: [three points, three normals, colour]
function load(name) {
  if (models.has(name)) return models.get(name);
  const file = `${work}/${name}.glb`, source = fileURLToPath(new URL(`marmor/${name}.marmor`, import.meta.url));
  execFileSync(MARMOR[0], [...MARMOR.slice(1), 'eval', '--scene', '--out', file, source], { stdio: ['ignore', 'ignore', 'inherit'] });
  const b = readFileSync(file), n = b.readUInt32LE(12), g = JSON.parse(b.subarray(20, 20 + n)), bin = b.subarray(28 + n), out = [];
  const read = i => {
    const a = g.accessors[i], v = g.bufferViews[a.bufferView], at = bin.byteOffset + (v.byteOffset ?? 0) + (a.byteOffset ?? 0);
    const [T, w] = [{ 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array }[a.componentType], a.type === 'VEC3' ? 3 : 1];
    return new T(bin.buffer.slice(at, at + a.count * w * T.BYTES_PER_ELEMENT));
  };
  const visit = (i, up) => {
    const node = g.nodes[i], put = (v, isPoint) => {
      if (isPoint) v = v.map((q, k) => q * (node.scale?.[k] ?? 1));
      v = spin(v, node.rotation ?? [0, 0, 0, 1]);
      return up(isPoint ? add(v, node.translation ?? [0, 0, 0]) : v, isPoint);
    };
    if (node.matrix || node.scale?.some(s => s !== node.scale[0])) throw new Error(`${name}: ${node.name} is stretched`);
    for (const p of node.mesh != null ? g.meshes[node.mesh].primitives : []) {
      const pos = read(p.attributes.POSITION), nor = read(p.attributes.NORMAL), idx = read(p.indices);
      const colour = g.materials[p.material].pbrMetallicRoughness.baseColorFactor.slice(0, 3), corner = (a, k) => [a[k * 3], a[k * 3 + 1], a[k * 3 + 2]];
      for (let t = 0; t < idx.length; t += 3) {
        const ks = [idx[t], idx[t + 1], idx[t + 2]], tri = [ks.map(k => put(corner(pos, k), true)), ks.map(k => put(corner(nor, k), false)), colour];
        out.push(tri);
        if (/_l(_?\d+)?$/.test(node.name)) out.push([...tri.slice(0, 2).map(vs => vs.map(([x, y, z]) => [-x, y, z]).reverse()), colour]);
      }
    }
    for (const c of node.children ?? []) visit(c, put);
  };
  for (const i of g.scenes[g.scene ?? 0].nodes) visit(i, v => v);
  models.set(name, out);
  return out;
}

for (const [path, parts] of Object.entries(PROPS).filter(([path]) => path.includes(process.argv[2] ?? ''))) {
  const mesh = { pos: [], nor: [], col: [], idx: [] };
  const corners = new Map();  // equal corners are shared: texture-props reads the edges of a face from that
  for (const [model, at, degrees = [0, 0, 0], size = 1] of parts) for (const [points, normals, colour] of load(model)) {
    // Lighter above, darker below, and no two faces quite alike
    const ns = normals.map(v => turn(v, degrees)), ps = points.map(p => add(turn(p, degrees).map(v => v * size), at)), up = ns[0][1];
    const plane = [...ns[0], ns[0].reduce((s, v, k) => s + v * ps[0][k], 0)].map(v => Math.round(v * 200)).reduce((h, v) => (h * 31 + v + 1e4) % 100003, 7);
    const f = colour[0] > 0.98 ? 1 : (up > 0 ? 0.92 + 0.16 * up : 0.92 + 0.3 * up) * (0.93 + 0.12 * plane / 100003);
    points.forEach((_, k) => {
      const corner = [...ps[k], ...ns[k], ...colour.map(v => Math.min(1, v * f))], key = corner.map(v => Math.round(v * 1e4)).join();
      if (!corners.has(key)) {
        corners.set(key, corners.size);
        mesh.pos.push(...corner.slice(0, 3)); mesh.nor.push(...corner.slice(3, 6)); mesh.col.push(...corner.slice(6));
      }
      mesh.idx.push(corners.get(key));
    });
  }
  mkdirSync(new URL(`../assets/props/${path.split('/')[0]}/`, import.meta.url), { recursive: true });
  writeGlb(new URL(`../assets/props/${path}.glb`, import.meta.url), mesh, path.split('/')[1]);
  if (mesh.idx.length / 3 > MOST && !BEFORE.test(path)) throw new Error(`${path}: ${mesh.idx.length / 3} triangles, at most ${MOST} (20 boxes)`);
  console.log(path.padEnd(28), mesh.idx.length / 3, 'tris');
}
