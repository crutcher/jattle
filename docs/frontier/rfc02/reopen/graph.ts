// The evaluator writes one graph with many roots. A term is a word
// in this graph, never an object address in Julia. See history.rt.
const NUM = 0x40000000, ATOM = 0x80000000, BIG = 0x07000000;
const cons = "std.List.Defs.◌∷◌", nil = "std.List.Defs.[]";
export type Term = number;

export class Graph {
  readonly w: Uint32Array;
  readonly moves: number;
  readonly roots: number[];
  private labels: string[][];
  private texts = new Map<number, string>();
  constructor(bytes: Uint8Array, readonly ctors: string[]) {
    this.w = new Uint32Array(Uint8Array.from(bytes).buffer);
    const w = this.w;
    this.moves = w[0]!;
    const count = w[1]!;
    if (!count || count + 2 >= w.length || bytes.length % 4) throw Error("Incomplete history");
    this.roots = Array.from(w.subarray(2, 2 + count));
    this.labels = ctors.map(s => s.startsWith("#record:") ? s.slice(8).split(",") : []);
    const starts = new Uint8Array(w.length);
    for (let i = 2 + count; i < w.length;) {
      starts[i] = 1;
      const n = w[i]! & 0xffffff, kind = w[i]! - n;
      if (i + n + 2 > w.length || (kind === BIG ? !n : kind !== 0 || !ctors[w[i+1]!]))
        throw Error("Invalid graph node");
      i += 2 + n;
    }
    const valid = (p: number) => p < NUM ? starts[p] === 1 : p < ATOM || !!ctors[p - ATOM];
    for (let i = 2 + count; i < w.length;) {
      const n = w[i]! & 0xffffff;
      if (w[i] === n)
        for (let k = i + 2; k < i + 2 + n; k++) if (!valid(w[k]!)) throw Error("Invalid graph edge");
      i += 2 + n;
    }
    for (const root of this.roots)
      if (!starts[root] || this.name(root) !== "#record:done,state,seen,log,rest,changed") throw Error("Invalid cursor");
  }

  name(p: Term) {
    if (p >= ATOM) return this.ctors[p - ATOM]!;
    if (p >= NUM || this.w[p]! >= BIG) return "ℕ";
    return this.ctors[this.w[p + 1]!]!;
  }

  tag(p: Term) {
    const name = this.name(p);
    return name.slice(name.lastIndexOf(".") + 1);
  }

  nat(p: Term): bigint {
    if (p >= NUM && p < ATOM) return BigInt(p - NUM);
    if (p >= NUM || this.w[p]! < BIG) throw Error("Expected a natural");
    let v = 0n;
    for (let i = p + 1 + this.w[p]! - BIG; i > p + 1; i--) v = v << 32n | BigInt(this.w[i]!);
    return v;
  }

  num(p: Term) {
    const v = p >= NUM && p < ATOM ? p - NUM : Number(this.nat(p));
    if (!Number.isSafeInteger(v)) throw Error("Expected a small index");
    return v;
  }

  fields(p: Term) { return this.labels[this.w[p+1]!]!; }
  arity(p: Term) { return p >= NUM ? 0 : this.w[p]!; }
  get(p: Term, key: number | string) {
    if (p < NUM) {
      const index = typeof key === "number" ? key : this.fields(p).indexOf(key);
      if (index >= 0 && index < this.arity(p)) return this.w[p + 2 + index]!;
    }
    throw Error(`No ${key} in ${this.name(p)}`);
  }

  *items(p: Term): Generator<Term> {
    while (this.name(p) === cons) {
      yield this.get(p, 0);
      p = this.get(p, 1);
    }
    if (this.name(p) !== nil) throw Error("Expected a list");
  }

  list(p: Term) { return Array.from(this.items(p)); }
  bytes(p: Term) { return Buffer.from(this.list(p).map(b => this.num(b))); }
  text(p: Term) {
    if (!this.texts.has(p)) this.texts.set(p, this.bytes(p).toString());
    return this.texts.get(p)!;
  }

  // Names include the maker. Tasks can both allocate object zero.
  ref(p: Term): string {
    const tail: number[] = [];
    while (this.tag(p) === "made") {
      tail.push(this.num(this.get(p, 1)));
      p = this.get(p, 0);
    }
    if (this.tag(p) !== "start") throw Error("Expected an object name");
    return [this.num(this.get(p, 0)), ...tail.reverse()].join(".");
  }

  map(p: Term) {
    const m = new Map<string, Term>();
    for (const pair of this.items(p)) m.set(this.ref(this.get(pair, 0)), this.get(pair, 1));
    return m;
  }

  // Same check as needs/reader/Keys.antt. Sharing saves a walk of
  // unchanged maps across successive checkpoints.
  checkNames() {
    const visited = new Map<Term, Set<Term>>();
    for (const cursor of this.roots) {
      const state = this.get(cursor, "state"), makers = this.get(state, "makers");
      if (!visited.has(makers)) visited.set(makers, new Set());
      const seen = visited.get(makers)!;
      const counts = this.map(makers);
      for (const field of ["makers", "numbers", "tasks", "heap"]) {
        const map = this.get(state, field);
        if (seen.has(map)) continue;
        seen.add(map);
        for (const pair of this.items(map)) {
          const key = this.get(pair, 0);
          if (this.tag(key) === "made") {
            const maker = counts.get(this.ref(this.get(key, 0)));
            if (!maker || this.nat(this.get(key, 1)) >= this.nat(this.get(maker, "made")))
              throw Error("A checkpoint could reuse an object name");
          }
        }
      }
    }
  }
}

// Compare every constructor and limb without relying on identical sharing.
// Omit only the write observations that inspection adds to the cursor.
export function compareCuts(saved: Graph, actual: Graph, pairs: [number, number][]) {
  const seen = new Map<number, number>();
  for (const [i,j] of pairs) {
    const left = saved.roots[i]!, right = actual.roots[j]!;
    const todo: number[] = [];
    for (const field of ["done", "state", "seen", "log", "rest"])
      todo.push(saved.get(left, field), actual.get(right, field));
    while (todo.length) {
      const y = todo.pop()!, x = todo.pop()!;
      if (x >= NUM && x === y || seen.get(x) === y) continue;
      const mismatch = () => Error(`Replay differs at checkpoint ${i} (${saved.name(x)}, ${actual.name(y)})`);
      if (saved.name(x) !== actual.name(y)) throw mismatch();
      if (saved.name(x) === "ℕ") {
        if (saved.nat(x) !== actual.nat(y)) throw mismatch();
        continue;
      }
      if (saved.arity(x) !== actual.arity(y)) throw mismatch();
      seen.set(x,y);
      for (let k = 0; k < saved.arity(x); k++) todo.push(saved.get(x,k), actual.get(y,k));
    }
  }
}
