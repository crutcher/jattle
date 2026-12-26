// bun flatten.ts FUNCTION Module [--image ImageModule] [--source FILE.jl]
// Explore with abstract words and addresses. At every cut, emit an equation
// for the actual state. Only the checker can decide whether those cuts suffice.
import { args, code, fun, heads, keep, label, number } from "./input";
import { fail, lit, nice, shape, show, type T } from "./terms";
import { generate, query, questions } from "./checker";

const began = performance.now(), N = code.length;
const list = (xs: (number | string)[]) => xs.length ? `[ ${xs.join(", ")} ]` : "[]";
function items(t: T): T[] {
  const out: T[] = [];
  while (t.op === "∷") { out.push(t.args[0]!); t = t.args[1]!; }
  if (t.op !== "[]") fail("open list: " + shape(t).slice(0, 140));
  return out;
}
const terms = (...parts: string[]) => parts.filter(Boolean).join(" ");
const group = (names: string[], type: string) => names.length ? `(${names.join(" ")} : ${type})` : "";
const indent = (s: string) => s.replace(/^(?=.)/gm, "  ");
const block = (parts: string[], open = false) => parts.length > 1
  ? `${open ? "abbrev " : ""}mutual\n${indent(parts.join("\n"))}` : parts.join("");
const apply = (op: string, ...args: string[]) => `(${terms(op, ...args)})`;
const word = (v: T) => {
  if (v.op !== "bits" || shape(v.args[0]!) !== "named(16,empty)") fail("expected an Int64: " + shape(v).slice(0, 140));
  return show(nice(v.args[1]!), true);
};
const vectors = args.filter(a => a.kind === "vec");
const boxes = args.filter(a => a.kind === "box");
const vec = vectors.length > 0, two = vectors.length === 2;
if (vectors.length > 2 || boxes.length > 1 || (vec && boxes.length)) fail("unsupported combination of argument objects");
const refNames = vec ? (two ? ["dest", "src"] : ["dest"]) : ["addr"];
const names = ["a", "b"];
const words = args.filter(a => a.kind === "word").map(a => a.name);
const argList = (probe: boolean) => list(args.map(a => {
  if (a.kind === "word") return `i ${a.name}`;
  if (a.kind === "box") return `ref ${a.ty} ${probe ? "addr" : "loc.p"}`;
  const n = vectors.indexOf(a);
  return "vector_at " + (probe ? refNames[n] : names[n] + ".front.p");
}));
const call = (probe: boolean) => `calls ${probe ? "(record w { below = [] })" : "w"} g (fn ${number}) ${argList(probe)}`;
type Box = { ty: string; size?: string };
let box: Box | undefined = boxes[0] && { ty: boxes[0].ty };
const local = () => box?.size !== undefined;
const loc = () => local() ? `(fresh w ${box!.size})` : "loc";
const refs = () => vec ? names.slice(0, vectors.length).map(a => a + ".front.p") : box ? [loc() + ".p"] : [];
const locations = () => vec ? group(names.slice(0, vectors.length), "Vec") : boxes.length ? "(loc : Loc)" : "";
const initial = () => vec ? ["xs0", ...(two ? ["ys", "same"] : [])] : boxes.length ? ["r0"] : [];
const dataParams = () => vec ? group(two ? ["xs0", "ys"] : ["xs0"], "List ℕ") + (two ? " (same : Bool)" : "") : boxes.length ? "(r0 : ℕ)" : "";
const pre = () => vec ? "(initial_a : Has a xs0 w.heap)" + (two ? " (link : Link a b same ys w.heap)" : "")
  : boxes.length ? `(initial_a : get loc.p w.heap ≡ some (object ${box!.ty} loc r0))` : "";
const env = () => terms("(w : Rest) (g : Frame)", locations(), group(words, "ℕ"), dataParams());
const evars = () => terms("w g", (vec ? names.slice(0, vectors.length) : boxes.length ? ["loc"] : []).join(" "), ...words, ...initial());
const proofEnv = () => terms(env(), pre());
const proofArgs = () => terms(evars(), pre() ? "initial_a" : "", two ? "link" : "");
const inside = () => apply("inside", evars());
const caller = () => local() ? apply("grown", "w", box!.size!) : "w";

// Replace just the numeric payloads of slots and live SSA cells by variables.
// A tuple (including the iterator's state) may contain several such payloads.
type Head = { pc: number; slots: T[]; live: T[]; nums: string[]; loose: string[]; def: string; tree?: Tree };
const found = new Map<number, Head>();
function fields(t: T, stem: string, nums: string[], actual?: T): string {
  if (t.op === "bits") {
    const v = actual ? show(nice(actual.args[1]!), true) : stem;
    nums.push(v);
    return shape(t.args[0]!) === "named(16,empty)" ? `i ${v}` : `bits ${show(t.args[0]!, true)} ${v}`;
  }
  if (t.op === "struct" || t.op === "more" || t.op === "some") {
    return t.op + " " + t.args.map((part, n) => {
      if (t.op === "struct" && n === 0) return show(part, true);
      return part.args.length ? `(${fields(part, stem + (t.op === "more" ? n : ""), nums, actual?.args[n])})` : show(part);
    }).join(" ");
  }
  return show(t);
}
const addresses = () => box || vec ? refNames : [];
const atParams = (h: Head) => terms(group(h.nums, "ℕ"), group(h.loose, "Cell"), `(c : Cells ${N})`);
const atVars = (h: Head) => terms(...h.nums, ...h.loose, "c");
function register(pc: number, slots: T[], live: T[]) {
  if (found.has(pc)) return;
  const h: Head = { pc, slots, live, nums: [], loose: [], def: "" };
  const vals = slots.map((slot, n) => {
    const key = label(n) + (n + 1);
    if (slot.op === "none") { h.loose.push(key); return key; }
    return fields(slot, key, h.nums);
  });
  const keepers = live.map((cell, j) => fields(cell, "ssa" + keep[j], h.nums));
  const last = Math.max(0, ...keep);
  let cs = "c" + ".1".repeat(last);
  for (let k = last; k >= 1; k--)
    cs = `(${keepers[keep.indexOf(k)] ?? "c" + ".1".repeat(k - 1) + ".0"}, ${cs})`;
  const refs = addresses();
  h.def = `abbrev pub at${pc} : ${terms("(w : Rest)", group(refs, "Ref"), atParams(h))} → State
at${pc} ${terms("w", ...refs, atVars(h))} = state_at w (body_of ${number}) ${pc} ${list(vals)} (cells ${N} ${cs})\n`;
  found.set(pc, h);
}

type Memory = { heap: string; value: string; has: string };
// Probe names stand for arbitrary numbers. The emitted equation substitutes
// the real list lengths, lookup results and names, which may be large terms.
type Context = {
  root?: Head; state: string; mem: Memory; bind: Map<string, string>; facts: Map<string, string>;
};
type Tree = { moves: number; end: End };
type End =
  | { kind: "test"; id: number; cond: string; yes: Tree; no: Tree }
  | { kind: "read"; after: (s: string) => string; proof: (s: string) => string; next: Tree }
  | { kind: "jump"; to: number; nums: string[]; loose: string[]; mem: Memory }
  | { kind: "exit"; answer: string; mem: Memory; depth?: number };

const substitute = (s: string, c: Context) => s.replace(/\b\w+\b/g, k => c.bind.get(k) ?? k);
const track = (c: Context, j: number) => {
  const m = c.mem;
  return j === 0 ? { xs: m.value, has: m.heap === "w.heap" ? "initial_a" : `${m.has}.0`, a: "a" } :
    { xs: `(cond same ${m.value} ys)`, has: `(source a b same ${m.value} ys w.heap ${m.heap} link ${m.has})`, a: "b" };
};
const outcomes = new Set<string>();
let vectorReturn: boolean | undefined;
function scan(c: Context, first: boolean): [number, T] {
  const h = c.root;
  const params = terms("(w : Rest)", h ? atParams(h) : terms("(g : Frame)", group(words, "ℕ")),
    group(["dest", "src", "addr", "memA", "memB"], "Ref"), group([...c.bind.keys()], "ℕ"));
  const vars = terms("w", h ? atVars(h) : terms("g", ...words), "dest src addr memA memB", ...c.bind.keys());
  return query(`${h?.def ?? ""}
abbrev question : ${params} → ℕ × Mark
question ${vars} = scan 400 ${!first} 0 ${h ? 1 : 2} ${list(heads)} ${list(keep)} (${c.state})
`);
}

function explore(c: Context, first = true, count = 0, level = 0): Tree {
  if (questions > 240 || level > 120) fail("too many paths or pauses");
  const [k, event] = scan(c, first);
  const [x, y, z] = event.args as [T, T, T];
  const here = `(moved ${k} (${c.state}))`;
  const moves = count + k, m = c.mem;
  const advance = (state: string, mem = m) => explore({ ...c, state, mem }, false, moves + 1, level + 1);
  const resume = (state: string, after: (s: string) => string, proof: (s: string) => string, mem = m): Tree => ({
    moves: moves + 1, end: { kind: "read", after, proof, next: explore({ ...c, state, mem }, false, 0, level + 1) },
  });
  const load = (probe: string, real: string, fact: string) => resume(`after_read ${here} ${probe}`,
    s => `after_read ${s} ${real}`, s => `reading ${s} (todo ${s}) ${real} ${fact}`);
  const val = (v: string) => `(some (some (${v})))`;
  const name = (value: string) => {
    const key = "num_" + c.bind.size;
    c.bind.set(key, value);
    return key;
  };
  switch (event.op) {
    case "test": {
      if (lit(x) !== undefined) return advance(`moved 1 ${here}`);
      const t = nice(x);
      if (t.op !== "cond" || shape(t.args[1]!) !== "1" || shape(t.args[2]!) !== "0") fail("unknown test " + shape(t).slice(0, 180));
      const cond = substitute(show(t.args[0]!), c);
      const child = (b: boolean) => {
        const facts = new Map(c.facts);
        facts.set(cond, b ? `test′${level}` : "false");
        return explore({ ...c, facts, bind: new Map(c.bind), state: `after_test ${here} ${b}` }, false, 0, level + 1);
      };
      return { moves: moves + 1, end: { kind: "test", cond, yes: child(true), no: child(false), id: level } };
    }
    case "create": {
      if (box || vec || c.root) fail("only one allocation before the loop");
      const cells = items(z);
      if (cells.length !== 1 || cells[0]!.op !== "some") fail("expected one initialized field");
      const init = word(cells[0]!.args[0]!);
      box = { ty: show(x, true), size: show(y) };
      return advance(`assume_name ${here} addr`, {
        value: init, heap: `(allocated w ${box.size} ${box.ty} ${init})`,
        has: `(initial w ${box.size} ${box.ty} ${init})`,
      });
    }
    case "read_at": {
      if (x.op === "addr" && box && y.op === "0")
        return load(val("i " + name(m.value)), val("i " + m.value), `(first ${box.ty} ${loc()} ${m.value} w.heap ${m.heap} ${m.has}${local() ? ".0" : ""})`);
      const j = refNames.indexOf(x.op);
      if (!vec || j < 0) fail("unknown read " + shape(event));
      const { xs, has, a } = track(c, j);
      if (y.op === "1") return load(val("tuple " + name(`(len ${xs})`)), val(`tuple (len ${xs})`), `(size_is ${a} ${xs} ${m.heap} ${has})`);
      if (y.op === "0") return load(val(`element_at ${j ? "memB" : "memA"} 0`), val(`element_at ${a}.mem.p 0`), `(mem_is ${a} ${xs} ${m.heap} ${has})`);
      return fail("unsupported header field");
    }
    case "write_at": {
      if (x.op !== "addr" || !box || y.op !== "0" || z.op !== "some") fail("unknown write " + shape(event));
      const v = substitute(word(z.args[0]!), c);
      return advance(`moved 1 ${here}`, {
        value: v, heap: `(write ${loc()}.p 0 ${v} ${m.heap})`,
        has: `(${local() ? "replaced" : "updated"} ${box.ty} ${loc()} ${m.value} ${v} w.heap ${m.heap} ${m.has})`,
      });
    }
    case "access": {
      const j = ["memA", "memB"].indexOf(x.op);
      if (!vec || j < 0) fail("unknown Memory");
      const vs = items(y);
      const { xs, has, a } = track(c, j);
      const item = vs[1]!;
      if (item.op !== "item") fail("expected a MemoryRef");
      const fresh = vs.length === 4 && vs[2]!.op === "bits";
      const raw = fresh ? word(vs[2]!) : show(nice(item.args[2]!), true);
      // On a closed word AnTT computes both the offset and the successor in ltb.
      const rawIndex = !fresh ? raw : /^\d+$/.test(raw) ? String(BigInt.asUintN(64, BigInt(raw) - 1n)) : apply("sub", raw, "1");
      const index = substitute(rawIndex, c);
      const cond = /^\d+$/.test(index) ? `leb ${BigInt(index) + 1n} (len ${xs})` : `ltb ${index} (len ${xs})`;
      const e = c.facts.get(cond);
      if (!e || e === "false") fail(`no successful check for ${cond}, saw ${[...c.facts.keys()]}`);
      if (fresh) return resume(`after_value ${here} (element_at ${x.op} ${rawIndex})`,
        s => `after_value ${s} (element_at ${a}.mem.p ${index})`,
        s => `point ${a} ${xs} ${s} ${has} ${substitute(raw, c)} ${e}`);
      if (vs.length === 4) {
        const value = `(get_word ${xs} ${index})`;
        return resume(`after_value ${here} (i ${name(value)})`, s => `after_value ${s} (i ${value})`,
          s => `fetch ${a} ${xs} ${s} ${has} ${index} ${e}`);
      }
      if (j || vs.length !== 5) fail("only writes to first vector");
      writes = true;
      const rawVal = word(vs[2]!);
      const v = substitute(rawVal, c);
      return resume(`doing ${here} (storing ${x.op} ${rawIndex} ${rawVal})`,
        s => `doing ${s} (storing a.mem.p ${index} ${v})`,
        s => `save a ${xs} ${s} ${has} ${index} ${v} ${e}`, {
          value: `(set ${xs} ${index} ${v})`, heap: `(write a.mem.p ${index} ${v} ${m.heap})`,
          has: `(set_word a ${xs} w.heap ${m.heap} ${index} ${v} ${m.has} ${e})`,
        });
    }
    case "jump": {
      const to = Number(x.op), slots = items(y), live = items(z);
      register(to, slots, live);
      const h = found.get(to)!, nums: string[] = [], loose: string[] = [];
      h.slots.forEach((slot, i) => {
        const actual = slots[i]!;
        if (slot.op === "none") loose.push(show(nice(actual), true));
        else fields(slot, "", nums, actual);
      });
      h.live.forEach((cell, i) => fields(cell, "", nums, live[i]!));
      return { moves, end: { kind: "jump", to, nums: nums.map(v => substitute(v, c)), loose, mem: m } };
    }
    case "result": {
      let answer: string;
      const destination = vec && x.op === "ref" && x.args[1]!.op === "dest";
      if (vectorReturn !== undefined && vectorReturn !== destination) fail("mixed vector and word returns");
      vectorReturn = destination;
      if (destination) {
        answer = `returned ${m.value}`;
      } else if (box || vec) answer = terms("returned", substitute(word(x), c), box ? m.value : "");
      else answer = x.op === "bits" && shape(x.args[0]!) === "named(16,empty)" ? `i ${word(x)}` : show(nice(x));
      return { moves: moves + 1, end: { kind: "exit", mem: m, answer } };
    }
    case "raised": {
      const values = y.args[1];
      const ref = values?.args[0];
      const j = refNames.indexOf(ref?.args[1]?.op ?? "");
      const tuple = values?.args[1]?.args[0];
      if (!vec || j < 0 || tuple?.op !== "struct" || shape(y.args[0]!) !== "named(56,empty)") fail("exception " + shape(y).slice(0, 170));
      const index = substitute(word(tuple.args[1]!.args[0]!), c);
      const which = j ? "bounds_b" : "bounds_a";
      outcomes.add(which);
      return { moves, end: { kind: "exit", mem: m, depth: Number(x.op) - (c.root ? 0 : 1), answer: `${which} ${index}` } };
    }
    default: return fail(`cannot advance past ${shape(event).slice(0, 160)}`);
  }
}

function discover(): Tree {
  const entry = explore({
    state: call(true), bind: new Map(), facts: new Map(),
    mem: { heap: "w.heap", value: vec ? "xs0" : "r0", has: "(initial_a, λ q d. refl)" },
  });
  for (const h of found.values()) {
    h.tree = explore({
      root: h, bind: new Map(), facts: new Map(),
      state: terms(`at${h.pc} (record w { below = [] })`, ...addresses(), atVars(h)),
      mem: { heap: "heap", value: vec ? "xs" : "r", has: "holds" },
    });
  }
  return entry;
}

// The same path tree is read twice, first as a plain function and then as
// a proof by induction on its fuel. Reads never spend fuel. A head does.
const objectMode = () => box || vec;
const type = () => objectMode() ? "Answer" : "Val";
const answer = (e: Extract<End, { kind: "exit" }>) => terms(e.answer, writes && (e.depth || !vectorReturn) ? e.mem.value : "");
const contents = (v: string) => vec ? terms(v, two ? "ys same" : "") : box ? v : "";
const current = () => vec ? "xs" : "r";
const logicalParams = (h: Head) => terms(group(h.nums, "ℕ"), vec
  ? group(two ? ["xs", "ys"] : ["xs"], "List ℕ") + (two ? " (same : Bool)" : "") : box ? "(r : ℕ)" : "");
function plain(t: Tree, fuel: string): string {
  const e = t.end;
  switch (e.kind) {
    case "read": return plain(e.next, fuel);
    case "test": return `cond (${e.cond}) (${plain(e.yes, fuel)}) (${plain(e.no, fuel)})`;
    case "jump": return terms(`from${e.to}`, fuel, ...e.nums, contents(e.mem.value));
    case "exit": return `some (${answer(e)})`;
  }
}

const postArgs = () => terms("w g", (vec ? names.slice(0, vectors.length) : boxes.length ? ["loc"] : []).join(" "));
const post = () => apply("Post", postArgs());
const invariant = (value: string, heap: string) => box ? `${local() ? "Extra" : "Holds"} ${box.ty} ${loc()} ${value} w.heap ${heap}` : `Tracks a ${value} w.heap ${heap}`;
const mutates = () => writes || !!box;
const output = (s: string) => mutates() ? `(h : Map Obj) × ${invariant(vec ? "out" : "last", "h")} × (${s})` : s;
const outRest = () => mutates() ? apply("with_heap", "h", caller()) : "w";
function answerDef() {
  if (!objectMode()) return "";
  return `pub data Answer : Type 0 where
  returned : ${box ? "ℕ → ℕ" : vectorReturn ? "List ℕ" : writes ? "ℕ → List ℕ" : "ℕ"} → Answer
${[...outcomes].map(k => `  ${k} : ℕ → ${writes ? "List ℕ → " : ""}Answer\n`).join("")}`;
}
function postDef() {
  const arg = box ? "returned n last" : vectorReturn ? "returned out" : writes ? "returned n out" : vec ? "returned n" : "out";
  const val = vectorReturn ? "(vector_at a.front.p)" : objectMode() ? "(i n)" : "out";
  return `abbrev pub Post : ${terms("(w : Rest) (g : Frame)", locations())} → ${type()} → State → Type 0
Post ${postArgs()} ${objectMode() ? `(${arg})` : arg} s = ${output(`s ≡ got_back ${outRest()} g ${val}`)}
${[...outcomes].map(k =>
    `Post ${postArgs()} (${k} j${writes ? " out" : ""}) s = ${output(`Throws image ${outRest()} g (bounds_error ${k.slice(-1)}.front.p j) s`)}\n`
  ).join("")}`;
}
const heapArg = (heap: string) => mutates() ? heap : "w.heap";
function at(h: Head, mem: Memory, vars: string) {
  let w = inside();
  if (local()) w = apply("grown", w, box!.size!);
  if (mutates()) w = apply("with_heap", mem.heap, w);
  return apply(`at${h.pc}`, w, ...refs(), vars);
}
function proofHead(h: Head, mem: Memory, vars: string) {
  return terms(vars, objectMode() ? mem.value : "", mutates() ? mem.heap : "", objectMode() ? mem.has : "");
}

function follow(node: Tree, fuel: string, n = 0, hyp = "eq"): string {
  const e = node.end;
  const s = `state′${n}`, t = `state′${n + 1}`, atMove = `(moved ${node.moves - 1} ${s})`;
  const step = (target: string, proof: string, rest: string) =>
    `let ${t} = ${target} in\nstep ${post()} z ${s} ${node.moves} ${t} (${proof}) (\n${indent(rest)})`;
  switch (e.kind) {
    case "test": {
      const branch = (b: boolean) => {
        const next = b ? e.yes : e.no;
        const action = step(`after_test ${atMove} ${b}`, `ap (after_test ${atMove}) test′${e.id}`, follow(next, fuel, n + 1, `eq′${e.id}`));
        return `  (λ test′${e.id} eq′${e.id}.\n${indent(indent(action))})`;
      };
      return `choose (${e.cond}) (${plain(e.yes, fuel)}) (${plain(e.no, fuel)}) z\n${branch(true)}\n${branch(false)}\n  ${hyp}`;
    }
    case "read":
      return step(e.after(atMove), e.proof(atMove), follow(e.next, fuel, n + 1, hyp));
    case "jump": {
      const h = found.get(e.to)!;
      const vars = terms(...e.nums, ...e.loose, `(vals_of ${N} (moved ${node.moves} ${s}))`);
      return step(at(h, e.mem, vars), "refl", `from${h.pc}_is ${fuel} ${proofArgs()} ${proofHead(h, e.mem, vars)} z ${hyp}`);
    }
    case "exit": {
      const last = e.depth ? `(upto ${e.depth} (task_of (moved ${node.moves} ${s})).stack, refl, refl, refl)` : "refl";
      const witness = mutates() ? `(${e.mem.heap}, ${e.mem.has}, ${last})` : last;
      return `finish ${post()} z ${s} ${node.moves} (${answer(e)}) ${hyp}\n  ${witness}`;
    }
  }
}
function fromProof(h: Head) {
  const v = current(), m = { value: v, heap: "heap", has: "holds" };
  const view = objectMode() ? terms(group([v], vec ? "List ℕ" : "ℕ"), mutates() ? "(heap : Map Obj)" : "", `(holds : ${invariant(v, heapArg("heap"))})`) : "";
  const start = at(h, m, atVars(h)), vars = terms(proofArgs(), proofHead(h, m, atVars(h)));
  const expr = terms(`from${h.pc} f`, ...h.nums, contents(v));
  return `pub from${h.pc}_is : (f : ℕ) ${terms(proofEnv(), atParams(h), view)} (z : ${type()})
    → ${expr} ≡ some z → Runs ${post()} z ${start}
from${h.pc}_is zero ${vars} z eq = empty_case z eq
from${h.pc}_is (suc f) ${vars} z eq =
  ${vec && !writes ? "let heap = w.heap in\n  " : ""}let state′0 = ${start} in
${indent(follow(h.tree!, "f"))}\n`;
}
function build() {
  const entry = discover(), all = [...found.values()];
  const pureParams = terms(dataParams(), group(words, "ℕ")), pureArgs = terms(...initial(), ...words);
  const machine = objectMode() ? `Runs ${post()} z` : "Back w g z";
  return `-- The plain function. None means that the fuel ran out.
${answerDef()}
${block(all.map(h => {
    const vars = terms(...h.nums, contents(current()));
    return `${all.length > 1 ? "" : "abbrev "}pub from${h.pc} : ℕ → ${logicalParams(h)} → Option ${type()}
from${h.pc} zero ${vars} = none
from${h.pc} (suc f) ${vars} = ${plain(h.tree!, "f")}\n`;
  }), true)}
abbrev pub plain : ℕ → ${pureParams} → Option ${type()}
plain f ${pureArgs} = ${plain(entry, "f")}

-- The caller's observation and the machine at each loop head.
${postDef()}
${all.length ? `abbrev pub inside : ${env()} → Rest
inside ${evars()} = rest_of (moved 1 (${call(false)}))
${all.map(h => h.def).join("\n")}
${block(all.map(fromProof))}` : ""}
-- Every answer is realized by a finite run of the definition.
pub computed : (f : ℕ) ${proofEnv()} (z : ${type()})
    → plain f ${pureArgs} ≡ some z → ${machine} (${call(false)})
computed f ${proofArgs()} z eq =
  let state′0 = ${call(false)} in
${indent(follow(entry, "f"))}
`;
}
let writes = false;
generate(build);
console.log(`${fun}: ${N} statements, ${found.size} loop(s), ${questions} questions, checked in ${((performance.now() - began) / 1000).toFixed(1)} s`);
