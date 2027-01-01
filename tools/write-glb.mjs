// One mesh with vertex colours as a GLB, as tools/texture-props.mjs expects it. mesh: flat arrays pos, nor, col, idx.
import { writeFileSync } from 'node:fs';

export function writeGlb(path, mesh, name) {
  const pos = new Float32Array(mesh.pos), nor = new Float32Array(mesh.nor), color = new Float32Array(mesh.col), idx = new Uint16Array(mesh.idx);
  const min = [0, 1, 2].map(k => Math.min(...mesh.pos.filter((_, i) => i % 3 === k))), max = [0, 1, 2].map(k => Math.max(...mesh.pos.filter((_, i) => i % 3 === k)));
  const parts = [pos, nor, color, idx].map(a => Buffer.from(a.buffer)); let off = 0;
  const views = parts.map((b, i) => { const v = { buffer: 0, byteOffset: off, byteLength: b.length, target: i === 3 ? 34963 : 34962 }; off += b.length; return v; });
  const n = pos.length / 3, attr = (i, extra) => ({ bufferView: i, componentType: 5126, count: n, type: 'VEC3', ...extra });
  const gltf = {
    asset: { version: '2.0', generator: 'gen-furniture.mjs' }, scene: 0, scenes: [{ nodes: [0] }], nodes: [{ mesh: 0, name }],
    meshes: [{ name, primitives: [{ attributes: { POSITION: 0, NORMAL: 1, COLOR_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ name, pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: 1 }, ...(mesh.glow ? { emissiveFactor: mesh.glow } : {}) }],  // glow: the whole piece gives light
    accessors: [attr(0, { min, max }), attr(1), attr(2), { bufferView: 3, componentType: 5123, count: idx.length, type: 'SCALAR' }],
    bufferViews: views, buffers: [{ byteLength: off }],
  };
  const pad = (b, fill) => Buffer.concat([b, Buffer.alloc((4 - b.length % 4) % 4, fill)]);
  const chunk = (b, type) => { const h = Buffer.alloc(8); h.writeUInt32LE(b.length, 0); h.write(type, 4, 'latin1'); return Buffer.concat([h, b]); };
  const body = Buffer.concat([chunk(pad(Buffer.from(JSON.stringify(gltf)), 0x20), 'JSON'), chunk(pad(Buffer.concat(parts), 0), 'BIN\0')]);
  const head = Buffer.alloc(12); head.write('glTF', 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(12 + body.length, 8);
  writeFileSync(path, Buffer.concat([head, body]));
}
