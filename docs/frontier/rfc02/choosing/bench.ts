// Bun model, unproved. Run with nice -n 19 bun bench.ts.
// One store per image and judge. IDs name exact immutable terms and answers.
// Term IDs are positive 31-bit numbers. Zero marks absence or a miss.
import { readFileSync } from "node:fs";
import { strict as assert } from "node:assert";

const choose = 1, fit = 2, sub = 3;
const capacity = 65536, maxArgs = 12, header = 4, stride = header + maxArgs;
const typeValue = 0x80000000;

// Frames hold operation, world or event, then a value handle for every
// operand. A sub frame holds two Ty IDs directly. Slot 0 of a call is f.
type Frame = Uint32Array;
class Store {
  hierarchy = 1;
  // World -> page directory -> page -> bucket version for the first ID.
  // This model has space for the initial snapshot and 16 changed pages.
  readonly roots = new Uint32Array(32768);
  readonly directory = new Uint32Array(18 * 256);
  readonly versions = new Uint32Array(65536 + 16 * 256);
  revisions = 0;
  readonly signatures = new Uint32Array(32768);
  // Values have a tag and payload. A type value's payload names the
  // represented term. Its lookup term (only, TypeVar, TypeofVararg) was
  // interned when the type was made. Other payloads name typeof(value).
  readonly values = new Uint32Array(262144);
  readonly asType = new Uint32Array(65536);
  readonly scratch = new Uint32Array(stride);
  readonly keys = new Uint32Array(capacity * stride);
  readonly answers = new Uint32Array(capacity);
  size = 0;
  probes = 0;

  constructor() {
    this.roots[30000] = 256;
    for (let page = 0; page < 256; ++page) this.directory[256 + page] = page * 256;
    this.versions.fill(1, 0, 65536); // first version of each bucket
  }

  // For an already validated edit affecting one bucket. The engine
  // must find *all* affected buckets or invalidate the whole snapshot.
  change(world: number, first: number): void {
    assert.ok(this.revisions < 16 && first > 0 && first < 65536);
    const old = this.roots[world - 1], root = (2 + this.revisions) * 256;
    const src = this.directory[old + (first >>> 8)], page = 65536 + this.revisions * 256;
    this.directory.copyWithin(root, old, old + 256);
    this.versions.copyWithin(page, src, src + 256);
    this.directory[root + (first >>> 8)] = page;
    this.versions[page + (first & 255)] = 2 + this.revisions++;
    this.roots[world] = root;
  }

  // 0 inserts nothing. All measured probes use 0. A production store
  // would evict or clear on its load bound, and fall back on wide calls.
  query(frame: Frame, insert = 0): number {
    const op = frame[0], index = frame[1], n = frame.length - 2;
    if (n > maxArgs || n < 1 || index >= this.roots.length) return 0;
    const key = this.scratch;
    key[0] = this.hierarchy;
    key[1] = (op << 4) | n;
    key[2] = index;
    key[3] = op === fit ? this.signatures[index] : 0;
    let hash = Math.imul(key[0] ^ key[1], 16777619);
    for (let j = 0; j < n; ++j) {
      const handle = frame[2 + j];
      const v = op === sub ? handle : this.values[handle];
      const t = v & typeValue ? this.asType[v & 0x7fffffff] : v;
      if (!t) return 0;
      key[header + j] = t;
      hash = Math.imul(hash ^ t, 16777619);
    }
    if (op === choose) {
      const root = this.roots[index], first = key[header];
      if (!root || first > 65535) return 0;
      const page = this.directory[root + (first >>> 8)];
      key[2] = this.versions[page + (first & 255)];
    }
    hash = Math.imul(hash ^ key[2], 16777619);
    hash = Math.imul(hash ^ key[3], 16777619);
    const start = (hash ^ (hash >>> 16)) & (capacity - 1);
    let slot = start;
    while (this.answers[slot] !== 0) {
      const base = stride * slot;
      let j = 0;
      while (j < header + n && this.keys[base + j] === key[j]) ++j;
      if (j === header + n) return this.answers[slot];
      slot = (slot + 1) & (capacity - 1);
    }
    if (insert !== 0) {
      assert.ok(this.size < capacity / 2);
      this.probes += 1 + ((slot - start) & (capacity - 1));
      this.keys.set(key, stride * slot);
      ++this.size;
      this.answers[slot] = insert;
    }
    return insert;
  }
}

const rows = readFileSync(import.meta.dir + "/counts.tsv", "utf8").trimEnd().split("\n").slice(1);
assert.equal(rows.length, 35);
const ids = new Map<string, number>();
function term(name: string): number {
  if (!ids.has(name)) ids.set(name, ids.size + 1);
  return ids.get(name)!;
}

function inputs(store: Store, op: number): Frame[] {
  let next = 1;
  function value(name: string): number {
    const handle = next++;
    if (name.startsWith("Only")) {
      const id = term(name.slice(4));
      store.values[handle] = typeValue | id;
      store.asType[id] = term(name);
    } else {
      store.values[handle] = term(name);
    }
    return handle;
  }
  return rows.map((row, i) => {
    const [fn, args] = row.split("\t");
    const names = ["typeof(" + fn + ")", ...args.split(",")];
    if (op === sub) return Uint32Array.of(sub, 0, term("Tuple:" + names.join(",")), term("Signature:" + i));
    if (op === fit) store.signatures[i] = term("Signature:" + i);
    return Uint32Array.of(op, op === choose ? 30000 : i, ...names.map(value));
  });
}

function checks(): void {
  const s = new Store();
  const calls = inputs(s, choose);
  for (const [i, c] of calls.entries()) assert.equal(s.query(c, i + 1), i + 1);
  for (const [i, c] of calls.entries()) assert.equal(s.query(c), i + 1);
  const a = calls[0], b = a.slice();
  // Different handles of the same type are interchangeable.
  s.values[1000] = s.values[b[2]];
  b[2] = 1000;
  assert.equal(s.query(b), 1);
  b[1] = 30001;
  s.roots[30001] = s.roots[30000]; // a new constant
  assert.equal(s.query(b), 1);
  b[1] = 30002;
  s.change(30002, s.values[calls[1][2]]); // an unrelated function
  assert.equal(s.query(b), 1);
  b[1] = 30003;
  s.change(30003, s.values[b[2]]);
  assert.equal(s.query(b), 0);
  assert.equal(s.query(a), 1); // old snapshot remains usable
  s.hierarchy++;
  assert.equal(s.query(a), 0);
  assert.equal(s.query(a, 150), 150);
  const f = Uint32Array.of(fit, 30000, ...a.slice(2));
  assert.equal(s.query(f), 0);
  assert.equal(s.query(f, 151), 151);
  s.signatures[30000] = 2;
  assert.equal(s.query(f), 0);
  assert.equal(s.query(Uint32Array.of(choose, 30000, a[3], a[2])), 0);
  assert.equal(s.query(Uint32Array.of(choose, 30000, a[2])), 0);
  assert.equal(s.query(new Uint32Array(3 + maxArgs)), 0);
  const typeArg = calls[rows.findIndex(r => r.startsWith("unwrap_unionall\tOnlyInt64\t"))];
  const scalar = typeArg.slice();
  s.values[1001] = term("Int64");
  scalar[3] = 1001;
  assert.equal(s.query(typeArg, 152), 152);
  assert.equal(s.query(scalar), 0);
  // Force the same starting slot with two different full keys. Check
  // both payloads after insertion under linear probing.
  const trial = new Store();
  const occupied = new Map<number, Frame>();
  for (let j = 1; j <= capacity + 1; ++j) {
    const c = Uint32Array.of(sub, 0, j, 7);
    trial.query(c, 10);
    const slot = trial.answers.indexOf(10);
    assert.ok(slot >= 0);
    trial.answers[slot] = 0;
    trial.size = 0;
    const prev = occupied.get(slot);
    if (prev) {
      trial.query(prev, 11);
      trial.query(c, 12);
      assert.equal(trial.query(prev), 11);
      assert.equal(trial.query(c), 12);
      return;
    }
    occupied.set(slot, c);
  }
  throw Error("no collision");
}

let seed = 74521;
function random(): number {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
  return seed;
}
const rounds = 1 << 20, samples = 11;
function run(store: Store, schedule: Frame[]): number {
  let total = 0;
  for (let j = 0; j < rounds; ++j) total += store.query(schedule[j & 65535]);
  return total;
}

function measure(label: string, op: number, large = false): void {
  const store = new Store();
  const frames = inputs(store, op);
  if (large) {
    // A synthetic population of equally short known questions, each
    // with a distinct function type. Keep the measured probe unchanged.
    for (let i = 0; i < 27500; ++i) {
      const c = frames[i % rows.length].slice();
      store.values[1000 + i] = 1000 + i;
      c[2] = 1000 + i;
      frames.push(c);
    }
  }
  for (const [i, c] of frames.entries()) assert.equal(store.query(c, i + 1), i + 1);
  for (const [i, c] of frames.entries()) assert.equal(store.query(c), i + 1);
  const schedule: Frame[] = [];
  let sum = 0;
  for (let j = 0; j < 65536; ++j) {
    const i = Math.floor(random() * frames.length / 4294967296);
    schedule.push(frames[i]);
    sum += i + 1;
  }
  const expected = sum * (rounds / schedule.length);
  const times: number[] = [], cpu: number[] = [];
  for (let j = -3; j < samples; ++j) {
    const usage = process.cpuUsage();
    const start = Bun.nanoseconds();
    const actual = run(store, schedule);
    const elapsed = Bun.nanoseconds() - start;
    const used = process.cpuUsage(usage);
    assert.equal(actual, expected);
    if (j >= 0) {
      times.push(elapsed / rounds);
      cpu.push(1000 * (used.user + used.system) / rounds);
    }
  }
  const sorted = [...times].sort((a, b) => a - b);
  console.log(label, store.size, "mean probes/key", (store.probes / store.size).toFixed(3),
              "checksum", expected, "median wall ns", sorted[5].toFixed(2),
              "median process ns", cpu.sort((a, b) => a - b)[5].toFixed(2),
              "wall trials", times.map(t => t.toFixed(2)).join(" "));
}

checks();
console.log("Bun", Bun.version, process.arch, "calls/trial", rounds, "trials", samples);
measure("choose", choose);
measure("fit", fit);
measure("sub", sub);
measure("choose+synthetic", choose, true);
