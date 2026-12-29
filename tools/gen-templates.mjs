// Writes the built-in building templates: ordinary blueprint files (core/Blueprint, format
// "building-blueprint" v1) in assets/templates/. The file name is the name in the list. Run: node tools/gen-templates.mjs
// Units are 0.5 m cells for blocks and walls, metres for pieces and furniture.
import { mkdirSync, writeFileSync } from 'node:fs';

const MATS = ['wood', 'core', 'stone', 'brick', 'plaster', 'thatch', 'marble', 'iron'];
const mat = n => MATS.indexOf(n);
const r4 = v => Math.round(v * 1e4) / 1e4;

class Plan {
  cells = new Map(); walls = new Map(); pieces = []; decor = [];
  fill(x0, y0, z0, x1, y1, z1, m) {
    for (let x = x0; x < x1; x++) for (let y = y0; y < y1; y++) for (let z = z0; z < z1; z++)
      m ? this.cells.set(`${x},${y},${z}`, [x, y, z, mat(m)]) : this.cells.delete(`${x},${y},${z}`);
  }
  // Thin wall on a grid line: along x at z = line (axis 0) or along z at x = line (axis 1).
  wall(axis, line, from, to, y0, y1, m) {
    for (let t = from; t < to; t++) for (let y = y0; y < y1; y++) {
      const [x, z] = axis ? [line, t] : [t, line], k = `${x},${y},${z},${axis}`;
      m ? this.walls.set(k, [x, y, z, axis, mat(m)]) : this.walls.delete(k);
    }
  }
  piece(id, m, x, y, z, yaw = 0) {
    this.pieces.push([this.pieces.length + 1, id, mat(m), r4(x), r4(y), r4(z), r4(yaw)]);
  }
  // Same fields as BuilderOps.DecorJson. w, d: footprint in cells before turning; h: height.
  put(type, x, y, z, turn, w, d, h, extra = {}) {
    const [fw, fd] = turn % 2 ? [d, w] : [w, d];
    this.decor.push({
      type, r: 0, pos: { x, y, z }, yaw: turn * Math.PI / 2, occ: [], host: { cells: [] },
      bounds: { minx: x - fw / 4, maxx: x + fw / 4, minz: z - fd / 4, maxz: z + fd / 4, top: r4(y + h) },
      ...extra, id: this.decor.length + 1,
    });
  }
  // A 1 x 1 m window, sill 1 m above the floor cell y.
  window(axis, line, at, y, m = 'wood') {
    this.wall(axis, line, at, at + 2, y + 2, y + 4, null);
    const along = (at + 1) / 2, across = line / 2;
    this.piece('windowFrame', m, axis ? across : along, (y + 3) / 2, axis ? along : across, axis ? Math.PI / 2 : 0);
  }
  door(axis, line, at, y, frame) {
    this.wall(axis, line, at, at + 2, y, y + 4, null);
    if (!frame) return;
    const along = (at + 1) / 2, across = line / 2;
    this.piece('doorFrame', frame, axis ? across : along, (y + 2) / 2, axis ? along : across, axis ? Math.PI / 2 : 0);
  }
  // Flight rising towards +x from (x, y), z = its middle; rises are piece heights, bottom up.
  flight(x, y, z, rises, m) {
    const id = { 2: 'stairs', 1: 'stairs1', 0.5: 'stairsHalf' };
    for (const r of rises) {
      this.piece(id[r], m, x + r / 2, y + r / 2 - 0.1 * Math.SQRT2, z, Math.PI / 2); // walking line = board top
      x += r; y += r;
    }
  }
  save(name, sx, sz) {
    const o = {
      format: 'building-blueprint', version: 1, name, size: [sx, sz],
      cells: [...this.cells.values()], walls: [...this.walls.values()], pieces: this.pieces,
      decor: this.decor, roofs: [], markers: [], mats: MATS,
    };
    const dir = new URL('../assets/templates/', import.meta.url);
    mkdirSync(dir, { recursive: true });
    writeFileSync(new URL(`${encodeURIComponent(name)}.blueprint.json`, dir), JSON.stringify(o) + '\n');
    console.log(`${name}: ${this.cells.size} cells, ${this.walls.size} walls, ${this.pieces.length} pieces, ${this.decor.length} furniture`);
  }
}

// Four floors of 10 x 8 m, 3 m from floor to floor, stairs all the way up along the back
// wall, and a ladder from the top floor to a roof terrace. Front (door) is +z.
function fourStory() {
  const p = new Plan(), W = 20, D = 16, STOREY = 6, FLOORS = 4;
  const slab = f => f * STOREY;           // cell level of a floor's slab
  const top = f => (slab(f) + 1) / 2;     // where feet stand, metres
  const outer = f => f < 2 ? 'stone' : 'brick'; // brick all the way up would be close to its limit

  for (let f = 0; f <= FLOORS; f++) p.fill(0, slab(f), 0, W, slab(f) + 1, D, f === 0 ? 'stone' : 'wood');
  // Outer walls run past the slab edges in one piece, so the load goes down the walls.
  for (let f = 0; f < FLOORS; f++)
    for (const [axis, line, to] of [[0, 0, W], [0, D, W], [1, 0, D], [1, W, D]])
      p.wall(axis, line, 0, to, slab(f), slab(f + 1), outer(f));
  const roof = slab(FLOORS);
  for (const [axis, line, to] of [[0, 0, W], [0, D, W], [1, 0, D], [1, W, D]])
    p.wall(axis, line, 0, to, roof, roof + 3, 'brick'); // slab edge and a 1 m parapet

  for (let f = 0; f < FLOORS; f++) {
    const y = slab(f) + 1;
    if (f < FLOORS - 1) {
      p.flight(4, top(f), 1, [2, 1], 'wood');           // x 4 to 7 m, z 0 to 2 m
      p.fill(9, slab(f + 1), 0, 14, slab(f + 1) + 1, 4); // opening with headroom above it
    }
    // Front and side windows; the ground floor has the door in the middle.
    for (const x of f === 0 ? [3, 15] : [3, 9, 15]) p.window(0, D, x, y);
    p.window(1, 0, 10, y);
    p.window(1, W, 10, y);
    // A cross wall between the two rooms, with a doorway, clear of the stairs.
    p.wall(1, 10, 5, D, y, slab(f + 1), 'wood');
    p.door(1, 10, 7, y);
  }
  p.door(0, D, 6, 1, 'wood');

  // Ladder on the back wall of the top floor, up through a 1 x 1 m hatch.
  p.fill(17, roof, 0, 19, roof + 1, 2);
  p.piece('ladder3', 'wood', 9, top(3) + 1.5, 0.125);

  // Ground floor: kitchen and dining room.
  p.put('stove', 9.25, top(0), 7, 3, 2, 2, 1);
  p.put('storageShelf', 9.5, top(0), 3.5, 3, 2, 1, 1.9);
  p.put('table', 7, top(0), 5.5, 0, 2, 2, 0.78);
  p.put('barrel', 0.5, top(0), 0.5, 0, 1, 1, 0.9);
  p.put('hearth', 0.75, top(0), 4, 1, 2, 2, 1);
  // First floor: workshop and store.
  p.put('workbench', 1, top(1), 6.75, 1, 3, 2, 0.9);
  p.put('chest', 9.5, top(1), 4, 3, 2, 1, 0.5);
  p.put('bookshelf', 9.5, top(1), 6.75, 3, 2, 1, 1.9);
  // Second floor: bedrooms.
  p.put('bed', 1, top(2), 6.75, 2, 2, 4, 0.6);
  p.put('bed', 9, top(2), 6.75, 2, 2, 4, 0.6);
  p.put('chest', 0.5, top(2), 4, 1, 2, 1, 0.5);
  // Top floor: study and one more bed.
  p.put('bed', 1, top(3), 6.75, 2, 2, 4, 0.6);
  p.put('bookshelf', 9.5, top(3), 6.75, 3, 2, 1, 1.9);
  p.put('table', 7, top(3), 6, 0, 2, 2, 0.78);
  p.save('Four-story house', W, D);
}

fourStory();
