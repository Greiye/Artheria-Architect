// Gives the vertex-coloured models under assets/props their textures: texture
// coordinates in metres with the grain along each part, and in the vertex colour's
// alpha which tile of machines/surfaces.webp the part wears (see machines/surfaces.gd),
// judged by its colour. Colours shrink from floats to bytes, which Godot does anyway,
// so files stay the same size. Running it again changes nothing.
// Run after tools/gen-furniture.mjs or after adding such a model: node tools/texture-props.mjs
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';

const FLAT = 0, WOOD = 1, METAL = 2, STONE = 3, CLOTH = 4, LEAF = 6, GRIT = 7, LEATHER = 8;
const root = new URL('../assets/props/', import.meta.url);
const KITS = ['furniture', 'tavern', 'cave', 'armory', 'market', 'plants', 'stations', 'props', 'smithy', 'temple', 'water', 'salt', 'ruin', 'training', 'town'];  // the dungeon kit has a texture of its own
const SOFT = /bed|rug|banner|doctorTable|book|Book|tapestry|curtains|scarecrow|foldingScreen|loom|throne|sack|market-stall/;  // whose strong colours are cloth
const GLASS = /stainedGlass|gems|potions|crystalBall|bottles|ritualCircle|alchemyTable|teal-pool|artifact/;  // strong colours there are glass or paint
const STRAW = /bread|cheese|hay|herbs|beehive|basket|scarecrow|archeryTarget|trainingDummy|treasureMap|sack/;  // yellow there is not brass
const COPPER = /copper/;  // red-brown there is metal, not wood
const GREEN = /fern|^pot$|vine|moss|cave|lily|^plants\//, ROCK = /stone|cave/;  // brown there is rock

// Linear colour of a part to what it is made of.
function madeOf(name, rgb) {
  const [r, g, b] = rgb.map(v => v ** (1 / 2.2));
  const hi = Math.max(r, g, b), lo = Math.min(r, g, b), sat = hi ? (hi - lo) / hi : 0;
  if (r > 0.93 && sat > 0.5) return FLAT;  // fire
  if (name.startsWith('plants/'))  // petals, berries and caps keep their plain colour
    return g >= r && g > b * 1.05 ? LEAF : r >= g && g >= b && sat < 0.62 ? WOOD : FLAT;
  if (GLASS.test(name) && sat > 0.4 && !(r >= g && g >= b && sat < 0.7)) return FLAT;
  if (COPPER.test(name) && r > b * 1.9 && g > r * 0.5 && g < r * 0.72) return METAL;
  if (STRAW.test(name) && r > b * 1.5 && g > r * 0.7 && hi > 0.62) return CLOTH;
  if (sat < 0.17 && !GREEN.test(name)) return hi > 0.8 ? CLOTH : b > r ? METAL : STONE;
  if (g >= r && g > b * 1.05 && GREEN.test(name)) return LEAF;
  if (hi > 0.78 && sat < 0.35) return CLOTH;  // linen, paper, wax
  if (r > b * 1.9 && g > r * 0.7 && hi > 0.62) return SOFT.test(name) ? CLOTH : METAL;  // brass
  if (r >= g && g >= b && g > r * 0.52 && sat > 0.2 || ROCK.test(name)) return ROCK.test(name) ? STONE : WOOD;
  return SOFT.test(name) ? CLOTH : /armory/.test(name) ? LEATHER : GRIT;
}

const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = a => { const l = Math.hypot(...a) || 1; return a.map(v => v / l); };
const TYPES = { 5121: Uint8Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const WIDTH = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 };

function dress(name, gltf, bin) {
  const read = i => {
    const a = gltf.accessors[i], v = gltf.bufferViews[a.bufferView], T = TYPES[a.componentType], w = WIDTH[a.type];
    const from = bin.byteOffset + (v.byteOffset ?? 0) + (a.byteOffset ?? 0);
    if (v.byteStride && v.byteStride !== w * T.BYTES_PER_ELEMENT) throw new Error(`${name}: interleaved`);
    return new T(bin.buffer.slice(from, from + a.count * w * T.BYTES_PER_ELEMENT));
  };
  const parts = [], views = [], accessors = [];
  let at = 0;
  const put = (data, type, componentType, target, more = {}) => {
    const bytes = Buffer.from(data.buffer, data.byteOffset, data.byteLength), pad = -bytes.length & 3;
    views.push({ buffer: 0, byteOffset: at, byteLength: bytes.length, target });
    accessors.push({ bufferView: views.length - 1, componentType, count: data.length / WIDTH[type], type, ...more });
    parts.push(bytes, Buffer.alloc(pad)); at += bytes.length + pad;
    return accessors.length - 1;
  };
  for (const mesh of gltf.meshes) for (const prim of mesh.primitives) {
    const A = prim.attributes, pos = read(A.POSITION), nor = read(A.NORMAL), idx = read(prim.indices), n = pos.length / 3;
    const colours = gltf.accessors[A.COLOR_0], raw = read(A.COLOR_0), w = WIDTH[colours.type];
    const rgb = i => [0, 1, 2].map(k => colours.componentType === 5126 ? raw[i * w + k] : raw[i * w + k] / 255);
    const P = i => [pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]], N = i => [nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2]];
    // Parts: triangles joined through corners at the same place.
    const boss = Array.from({ length: n }, (_, i) => i), find = i => { while (boss[i] !== i) i = boss[i] = boss[boss[i]]; return i; };
    const places = new Map();
    for (let i = 0; i < n; i++) {
      const k = P(i).map(v => Math.round(v * 1e4)).join();
      if (places.has(k)) boss[find(i)] = find(places.get(k)); else places.set(k, i);
    }
    for (let t = 0; t < idx.length; t += 3) { boss[find(idx[t + 1])] = find(idx[t]); boss[find(idx[t + 2])] = find(idx[t]); }
    // The grain follows a part's longest edge; the diagonal two triangles of one face share is none.
    const edges = new Map();
    for (let t = 0; t < idx.length; t += 3) for (let k = 0; k < 3; k++) {
      const a = idx[t + k], b = idx[t + (k + 1) % 3], key = a < b ? a * n + b : b * n + a;
      edges.set(key, (edges.get(key) ?? 0) + 1);
    }
    const grain = new Map(), sum = new Map();
    for (const [key, times] of edges) {
      if (times > 1) continue;
      const a = Math.floor(key / n), e = sub(P(key % n), P(a)), l = Math.hypot(...e), part = find(a);
      if (l > (grain.get(part)?.l ?? 0) + 1e-4) grain.set(part, { l, dir: unit(e) });
    }
    const uv = new Float32Array(n * 2), out = new Uint8Array(n * 4);
    for (let i = 0; i < n; i++) {
      const part = find(i), normal = N(i), c = rgb(i);
      let v = grain.get(part)?.dir ?? [0, 1, 0];
      if (Math.abs(dot(v, normal)) > 0.8) v = Math.abs(normal[1]) > 0.8 ? [1, 0, 0] : [0, 1, 0];
      const u = unit(cross(v, normal)); v = cross(normal, u);
      const shift = (part * 0.377) % 1;
      uv[i * 2] = dot(P(i), u) + shift; uv[i * 2 + 1] = dot(P(i), v) + shift * 3 % 1;
      if (!sum.has(part)) sum.set(part, [0, 0, 0, 0]);
      const s = sum.get(part);
      c.forEach((x, k) => { out[i * 4 + k] = Math.round(Math.min(1, x) * 255); s[k] += out[i * 4 + k] / 255; });
      s[3]++;
    }
    const tiles = new Map([...sum].map(([part, s]) => [part, madeOf(name, s.slice(0, 3).map(v => v / s[3]))]));
    for (let i = 0; i < n; i++) out[i * 4 + 3] = tiles.get(find(i)) * 2;
    const box = gltf.accessors[A.POSITION], I = gltf.accessors[prim.indices];
    prim.attributes = {
      POSITION: put(pos, 'VEC3', 5126, 34962, { min: box.min, max: box.max }), NORMAL: put(nor, 'VEC3', 5126, 34962),
      TEXCOORD_0: put(uv, 'VEC2', 5126, 34962), COLOR_0: put(out, 'VEC4', 5121, 34962, { normalized: true }),
    };
    prim.indices = put(idx, 'SCALAR', I.componentType, 34963);
    const count = {}; for (const t of tiles.values()) count[t] = (count[t] ?? 0) + 1;
    console.log(name.padEnd(24), JSON.stringify(count));
  }
  gltf.bufferViews = views; gltf.accessors = accessors; gltf.buffers = [{ byteLength: at }];
  return Buffer.concat(parts);
}

for (const kit of KITS) for (const file of readdirSync(new URL(kit + '/', root)).filter(f => f.endsWith('.glb')).sort()) {
  const url = new URL(`${kit}/${file}`, root), b = readFileSync(url), n = b.readUInt32LE(12);
  if (JSON.parse(b.subarray(20, 20 + n)).asset.extras?.culled) continue;  // finished by tools/cull-hidden.py, which goes last
  const gltf = JSON.parse(b.subarray(20, 20 + n)), bin = dress((['plants', 'stations', 'props'].includes(kit) ? kit + '/' : '') + file.replace('.glb', ''), gltf, b.subarray(28 + n));
  let json = Buffer.from(JSON.stringify(gltf)); json = Buffer.concat([json, Buffer.alloc(-json.length & 3, ' ')]);
  const head = Buffer.alloc(20), mid = Buffer.alloc(8);
  head.writeUInt32LE(0x46546c67); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + json.length + bin.length, 8);
  head.writeUInt32LE(json.length, 12); head.writeUInt32LE(0x4e4f534a, 16);
  mid.writeUInt32LE(bin.length); mid.writeUInt32LE(0x004e4942, 4);
  writeFileSync(url, Buffer.concat([head, json, mid, bin]));
}
