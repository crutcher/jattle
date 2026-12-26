// From unknown-inputs, after ./antt.sh check src. See base/README.md.
// _gcd yields a plain function with fuel and a proof for every caller.
// gcd, lcm and isqrt yield paths up to a return, named call or selected
// statement. gcd also has three concrete proofs through allocation and throw.
import { existsSync, readFileSync, writeFileSync } from "fs";
const fail = (why: string): never => { console.error(`stops: ${why}`); process.exit(1); };
const fun = process.argv[2]!;
const methods: Record<string, [string, number]> = {
  _gcd: ["BaseInner", 80], gcd: ["BaseOuter", 53], lcm: ["BaseLcmPaths", 136], isqrt: ["BaseSqrtPaths", 1295],
};
if (!Object.hasOwn(methods, fun)) fail("expected _gcd, gcd, lcm or isqrt");
const [mod, source] = methods[fun]!;
const here = import.meta.dir + "/..", file = `${here}/src/${mod}.antt`, began = performance.now();
const antt = process.env.ANTT ?? `${process.env.HOME}/.local/share/rattle-toolchains/3237c149/antt`;
// Queries need a registered module. Restore the old text if generation fails.
const saved = existsSync(file) ? readFileSync(file, "utf8") : undefined;
let finished = false;
process.on("exit", () => { if (!finished && saved !== undefined) writeFileSync(file, saved); });

// ---- the lowered code, from the image
const image = readFileSync(`${here}/src/BaseImage.antt`, "utf8");
const id = (name: string) => +(new RegExp(`^typeof⟨${name}⟩ = named (\\d+) empty`, "m").exec(image)?.[1] ?? fail(`no function ${name}`));
const number = id(fun);
const at = image.indexOf(`\n${fun}‹intfuncs·jl:${source}› = record`);
if (at < 0) fail(`missing method at intfuncs.jl:${source}`);
const text = image.slice(at).split("\n\n")[0]!;
const slotNames = /slots = \[([\s\S]*?)\]/.exec(text)![1]!.match(/'[^']*'/g)!.map(s => s.slice(1, -1));
const nargs = +/nargs = (\d+)/.exec(text)![1]!;
const code = [...text.slice(text.indexOf("code = ["), text.indexOf("lines = [")).matchAll(/^      (.*?),?  -- \d+$/gm)].map(m => m[1]!);
const heads = new Set(code.flatMap((s, n) => { const to = /^goto(?:ifnot .*)? (\d+)$/.exec(s); return to && +to[1]! <= n + 1 ? [+to[1]!] : []; }));
const N = code.length;

// ---- terms, as `antt nf` prints them
type T = { op: string; args: T[] };
const atom = (op: string): T => ({ op, args: [] });
function parse(s: string): T {
  const ts = s.match(/[()\[\]|]|[^\s()\[\]|]+/g)!; let p = 0;
  const skip = () => { let d = 0; do { const t = ts[p++]!; if (t === "(") d++; if (t === ")") d--; } while (d > 0); };
  const name = (t: string) => t.replace(/^.*\.(?=[^.]+$)/, "");
  function one(): T {
    const t = ts[p++]!;
    if (t === "[" && ts[p] === "]") { p++; return atom("[]"); }
    if (t === "(") { const e = expr(); if (ts[p++] !== ")") throw new Error(`parse at ${ts.slice(p - 6, p + 3).join(" ")}`); return e; }
    if (t === "λ") { const xs: string[] = []; for (;;) { const x = ts[p++]!; xs.push(x.replace(/\.$/, "")); if (x.endsWith(".")) break; } return { op: `λ ${xs.join(" ")}`, args: [expr()] }; }
    if (t === "elim") {
      const of = one(); if (ts[p] === "as") { p++; skip(); }
      const cases: T[] = []; p++;  // [
      while (ts[p - 1] !== "]") { let pat = ""; while (ts[p] !== "↦") pat += name(ts[p++]!) + " "; p++; cases.push({ op: pat.trim(), args: [expr()] }); p++; }
      return { op: "elim", args: [of, ...cases] };
    }
    return atom(/^\d+$/.test(t) ? t : name(t));
  }
  function expr(): T {
    let f = one(); const args: T[] = [];
    while (p < ts.length && ![")", "]", "|", "∷", "↦"].includes(ts[p]!)) args.push(one());
    if (args.length) f = f.args.length ? { op: "apply", args: [f, ...args] } : { op: f.op, args };
    if (ts[p] === "∷") { p++; f = { op: "∷", args: [f, expr()] }; }
    return f;
  }
  return expr();
}
const B64 = 1n << 64n, B63 = 1n << 63n;
const lit = (t: T) => /^\d+$/.test(t.op) ? BigInt(t.op) : undefined;
const shape = (t: T): string => t.args.length ? `${t.op}(${t.args.map(shape).join(",")})` : t.op;
// the same term with the names that the other files give to it. Whether it's the same, the checker says in the end
function nice(t: T): T {
  const shorthand = word(t); if (shorthand) return shorthand;
  t = { op: t.op, args: t.args.map(nice) };
  const [a, b] = t.args;
  if (t.op === "apply" && a!.op === "elim" && /^false\(λ (\S+) (\S+)\(\2\)\)\|true\(λ (\S+) (\S+)\(\3\)\)$/.test(a!.args.slice(1).map(shape).join("|"))) return { op: "cond", args: [a!.args[0]!, ...t.args.slice(1)] };
  if (t.op === "elim" && a!.op === "compare") {
    const [x, y] = a!.args as [T, T];
    const by = t.args.slice(1).map(shape).join(" ");
    if (by === "lt(true) eq(true) gt(false)") {
      if (y.op === "lifted") {
        if (x.op === "suc" && x.args[0]!.op === "lifted") return { op: "less", args: [x.args[0]!.args[1]!, y.args[1]!] };
        if (x.op === "lifted") return { op: "at_most", args: [x.args[1]!, y.args[1]!] };
        if (lit(x) !== undefined) return { op: "less", args: [atom(String((lit(x)! - 1n + B63) % B64)), y.args[1]!] };
      }
      return x.op === "suc" ? { op: "ltb", args: [x.args[0]!, y] } : { op: "leb", args: [x, y] };
    }
    if (by === "lt(false) eq(true) gt(false)") return { op: "eqb", args: [x, y] };
  }
  if (t.op === "◌%◌" && lit(b!) === B64 && a!.op === "◌+◌") {
    const [x, y] = a!.args as [T, T];
    if (lit(y) === B63) return { op: "lifted", args: [atom("64"), x] };
    if (lit(y) !== undefined && lit(y)! > B63) return { op: "sub", args: [atom("64"), x, atom(String(B64 - lit(y)!))] };
    if (y.op === "◌-◌" && lit(y.args[0]!) === B64) return { op: "sub", args: [atom("64"), x, y.args[1]!] };
    return { op: "add", args: [x, y] };
  }
  return t;
}
const used = new Set<string>();
function show(t: T, inner = false): string {
  const p = (s: string) => inner ? `(${s})` : s;
  if (lit(t) === B64) return p("2 ^ 64");
  if (!t.args.length) return t.op;
  used.add(t.op);
  if (/^◌\S+◌$/.test(t.op) && t.args.length === 2) return p(`${show(t.args[0]!, true)} ${t.op.slice(1, -1)} ${show(t.args[1]!, true)}`);
  if (/^(elim|λ|apply|record)/.test(t.op)) fail(`a term that the script can't write: ${shape(t).slice(0, 300)}`);
  return p(`${t.op} ${t.args.map(a => show(a, true)).join(" ")}`);
}

if (!readFileSync(`${here}/src/Lib.antt`, "utf8").includes(`pub mod ${mod}\n`)) fail(`register ${mod} in Lib.antt first`);

// ---- asking the checker
const uses = (body: string) => { const has = (n: string) => new RegExp(`(^|[\\s(\\[])${n.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}($|[\\s)\\],.])`, "m").test(body);
  const all: [string, string[]][] = [
    ["Prim.Native.Nat", ["bit_and", "bit_or", "bit_xor", "suc", "zero", "ℕ"]], ["Prim.Native.Nat", ["◌%◌", "◌*◌", "◌+◌", "◌-◌", "◌/◌", "◌^◌"]], ["native.Bool", ["eqb", "leb", "ltb"]], ["std.Bool", ["Bool", "cond", "false", "true"]],
    ["std.List", ["List", "[]", "◌∷◌"]], ["std.Option", ["Option", "none", "some"]], ["std.Path", ["ap", "refl", "◌∙◌", "◌≡◌"]], ["julia.Bits", ["lifted"]],
    ["julia.Run", ["lasts"]], ["julia.Choice", ["ours"]], ["unknown.BaseErrors", ["M", "call", "checked_abs", "both"]], ["julia.State", ["Cell", "Frame", "State", "Val", "bits", "empty", "named", "struct"]], ["julia.Verbs", ["Do"]], ["unknown.BaseCommon", ["add", "at_most", "fn", "i", "less", "moved", "together"]],
    ["unknown.BaseFlat", ["Back", "ended", "joined", "no_fuel", "split"]], ["unknown.BaseLocal", ["Cells", "Rest", "body_of", "calls", "cells", "got_back", "rest_of", "specialized", "state_at", "vals_of"]],
    ["unknown.BaseCalls", ["Site", "launch", "main", "within", "Callee", "Returns", "delivered", "hop", "through", "resumed", "Reaches"]], ["unknown.BaseScan", ["Hit", "scan"]], ["unknown.BaseNumbers", [...words, "up", "below_zero"]], ["unknown.Reads", ["after_test", "next_verb", "places", "slots_of"]]];
  const m = new Map<string, string[]>();
  for (const [from, names] of all) for (const n of names) { const op = /^◌(.*)◌$/.exec(n); if (n === "[]" || n === "◌∷◌" ? body.includes("[") : op ? body.includes(` ${op[1]} `) : has(n)) m.set(from, [...(m.get(from) ?? []), n]); }
  return [...m].map(([from, ns]) => `from ${from} use ${ns.join(", ")}`).join("\n"); };
let asked = 0;

// ---- the paths
type Node = { state: string; name: string; moves: number; end: End };
type End = { kind: "test"; test: T; yes: Node; no: Node } | { kind: "head"; to: number; slots: T[] } | { kind: "exit"; value: T };
type Head = { pc: number; slots: T[]; tree?: Node };
const found = new Map<number, Head>();
const label = (n: number) => /^[A-Za-z]\w*$/.test(slotNames[n]!) ? slotNames[n]! : `x`;
const isBits = (t: T) => t.op === "some" && t.args[0]!.op === "bits";
const known = (h: Head) => h.slots.flatMap((s, n) => isBits(s) ? [`${label(n)}${n + 1}`] : []);
const loose = (h: Head) => h.slots.flatMap((s, n) => s.op === "none" ? [`${label(n)}${n + 1}`] : []);
const ty = (t: T) => show(t, true);
const slotText = (h: Head) => h.slots.map((s, n) => isBits(s) ? `some (${valText(s.args[0]!, `${label(n)}${n + 1}`)})` : s.op === "none" ? `${label(n)}${n + 1}` : show(s)).join(", ").replaceAll(`struct (named ${number} empty) empty`, `fn ${number}`);
function valText(v: T, x: string) { return shape(v.args[0]!) === "named(16,empty)" ? `i ${x}` : `bits ${ty(v.args[0]!)} ${x}`; }
const value = (v: T): string => v.op === "bits" ? valText(v, show(nice(v.args[1]!), true)) : show(v);
const args0 = Array.from({ length: nargs - 1 }, (_, n) => `${label(n + 1)}0`);
const wild = (h: Head) => (loose(h).length ? ` (${loose(h).join(" ")} : Cell)` : "");
const headParams = (h: Head, w = "(w : Rest)") => `${w} (${known(h).join(" ")} : ℕ)${wild(h)} (c : Cells ${N})`;
const headVars = (h: Head) => `${[...known(h), ...loose(h)].join(" ")} c`;
const atDef = (h: Head) => `abbrev pub at${h.pc} : ${headParams(h)} → State\nat${h.pc} w ${headVars(h)} = state_at (specialized w) (body_of ${number}) ${h.pc} [ ${slotText(h)} ] (cells ${N} c)\n`;
const entryParams = `(w : Rest) (g : Frame) (${args0.join(" ")} : ℕ)`, entryVars = `w g ${args0.join(" ")}`;
const entryState = `calls w g (fn ${number}) [ ${args0.map(a => `i ${a}`).join(", ")} ]`;

function list(t: T): T[] { const out: T[] = []; while (t.op === "∷") { out.push(t.args[0]!); t = t.args[1]!; } return out; }
// A query never needs to print a whole state. The answer is a branch, loop,
// return, call or obstruction. Replay checks the move counts and every term.
function ask(defs: string, params: string, vars: string, type: string, term: string): T {
  const body = `${defs}\nabbrev query : ${params ? params + " → " : ""}${type}\nquery ${vars} = ${term}\n`;
  writeFileSync(file, `${uses(body)}\n${body}`);
  const run = (...args: string[]) => Bun.spawnSync(["nice", "-n", "19", antt, ...args, "-j", "1", "--process-memory", "3GiB", file, ...(args[0] === "nf" ? ["query"] : [])], { cwd: here });
  asked++;
  const out = run("nf", "--whole");
  if (out.exitCode) fail(out.stderr.toString().slice(0, 500) + run("check").stderr.toString().slice(0, 1200));
  return parse(out.stdout.toString().trim().replace(/^λ [^.]*\. /, ""));
}

// Match the checker's own normal forms, so 64 unfolded tests can be printed
// as low_zeros 64 x. Keep these operations closed in the arithmetic proofs.
const words = ["low_zeros", "ashr", "shl", "neg", "flipsign", "sub", "sle", "slt"];
const samples = ["low_zeros 64 arg1", "ashr 64 arg1 arg2", "shl 64 arg1 arg2", "neg 64 arg1",
  "flipsign 64 arg1 arg2", "sub 64 arg1 arg2", "sle 64 0 arg1", "slt 64 arg1 0", "slt 64 arg1 arg2"];
const isTest = (s: string) => /^(sle|slt) /.test(s);
const forms = list(ask("", "(arg1 arg2 : ℕ)", "arg1 arg2", "List ℕ",
  `[ ${samples.map(s => isTest(s) ? `cond (${s}) 1 0` : s).join(", ")} ]`));
if (forms.length !== samples.length) fail("reading normal forms of word operations");
const patterns = forms.map((t, n) => ({ term: isTest(samples[n]!) ? t.args[0]!.args[0]! : t, names: samples[n]!.split(" ") }));
function matches(p: T, t: T, found: Map<string, T>): boolean {
  if (p.op === "arg1" || p.op === "arg2") {
    if (found.has(p.op)) return shape(found.get(p.op)!) === shape(t);
    found.set(p.op, t);
    return true;
  }
  return p.op === t.op && p.args.length === t.args.length && p.args.every((x, n) => matches(x, t.args[n]!, found));
}
function word(t: T): T | undefined {
  for (const {term, names} of patterns) {
    const found = new Map<string, T>();
    if (matches(term, t, found)) return { op: names[0]!, args: names.slice(1).map(x => found.has(x) ? nice(found.get(x)!) : atom(x)) };
  }
}

// One function with no back edge. Each successful path gets its own lemma.
// At a named callee use a fresh word and require a proof of that return.
// Stop at effects. Prefixes ending at the designated cuts are reusable.
function routes() {
  const stop = fun === "gcd" ? ["_gcd"] : fun === "lcm" ? ["gcd"] : [];
  const ids = stop.map(id);
  const cut = fun === "lcm" ? "[ 16 ]" : fun === "isqrt" ? "[ 11 ]" : "[]";
  const numbers = args0.join(" "), actual = `${number} [ ${args0.map(a => "i " + a).join(", ")} ]`;
  let out = `mod _ (${numbers} : ℕ) where\n`;
  function path(state: string, name: string, depth: number, fresh: string[], facts: string[], steps: string[]) {
    const extra = fresh.length ? ` (${fresh.join(" ")} : ℕ)` : "";
    const xs = fresh.join(" ");
    const given = facts.map((_, i) => "h" + i).join(" ");
    const head = `path_${name}`;
    const def = (t: string, body: string) => {
      out += `\n  pub ${head} :${extra}${extra ? " →" : ""} ${facts.map(f => f + " → ").join("")}${t}\n  ${head} ${xs} ${given} = ${body}\n`;
    };
    const proof = (p: string, end: string) => steps.map(s => s.replaceAll("@", p)).join("\n    ") + end + ")".repeat(steps.length);
    const h = "h" + facts.length;
    let skip = 0;
    for (;;) {
      const fs = ids.length ? `[ ${ids.join(", ")} ]` : "[]";
      const hit = ask("", `(p : Site) (${numbers} ${xs} : ℕ)`, `p ${numbers} ${xs}`, "Hit",
        `scan 650 ${cut} ${fs} ${depth} ${skip} (moved ${skip} (${state}))`);
      const [k, x, y] = hit.args, n = Number(k?.op);
      if (process.env.TRACE) console.log(name, hit.op, n, x?.op);
      const t = `(moved ${n} (${state}))`;
      const hop = `hop ${n} (${state}) ${t} @ refl (`;
      if (hit.op === "test") {
        if (lit(y!) !== undefined) { depth = +x!.op; skip = n + 1; continue; }
        const b = nice(y!);
        if (b.op !== "cond" || show(b.args[1]!) !== "1" || show(b.args[2]!) !== "0") fail(`unexpected Bool: ${shape(b).slice(0, 300)}`);
        for (const side of ["true", "false"]) {
          const next = `after_test ${t} ${side}`;
          path(next, name + side[0], +x!.op, fresh, [...facts, `${show(b.args[0]!)} ≡ ${side}`],
            [...steps, `hop ${n + 1} (${state}) (${next}) @ (ap (after_test ${t}) ${h}) (`]);
        }
      } else if (hit.op === "invoke") {
        const [fn, a, b] = list(x!);
        const f = +fn!.args[0]!.args[0]!.args[0]!.op;
        const vs = `${f} [ ${value(a!.args[0]!)}, ${value(b!.args[0]!)} ]`;
        const r = `result${fresh.length}`;
        path(`resumed ${t} (i ${r})`, name + "c", 1, [...fresh, r], [...facts, `Callee ${vs} (i ${r})`],
          [...steps, hop, `through ${t} ${vs} (i ${r}) @ refl ${h} (`]);
      } else if (hit.op === "leave") {
        const val = `(${value(x!)})`, goal = `(delivered p ${val})`;
        out += `\n  end_${name} :${extra} (p : Site) → delivered p ${val} (moved ${n + 1} (${state}))\n`;
        out += `  end_${name} ${xs} main = refl\n  end_${name} ${xs} (within w g) = refl\n`;
        def(`Returns ${actual} ${val}`, `λ p.\n    ${proof(goal, `(${n + 1}, end_${name} ${xs} p)`)}`);
        console.log(name, ...facts, "returns", val);
      } else if (hit.op === "head") {
        const pc = x!.op, target = `at${pc}`;
        out += `\n  abbrev pub ${target} :${extra} (p : Site) → State\n  ${target} ${xs} p = ${t}\n`;
        def(`(p : Site) (P : State → Type 0) → Reaches (${target} ${xs} p) P → Reaches (launch p ${actual}) P`,
            `λ p P rest.\n    ${proof("P", hop.replace("@", "P") + "rest)")}`);
        console.log(name, ...facts, "to statement", pc);
      } else if (hit.op === "other") {
        console.log(name, ...facts, "effect at", n);
      } else fail(`${name}: ${hit.op}`);
      return;
    }
  }
  path(`launch p ${actual}`, "s", 0, [], [], []);
  return out;
}
// Arithmetic singles out these closed cases. Let the definition count their
// moves and check the heap predicates from BaseErrors by reduction.
function throws() {
  const cases = [
    ["left_zero", "0 M", "checked_abs", 2],
    ["right_zero", "M 0", "checked_abs", 2],
    ["both_min", "M M", "both", 3],
  ] as const;
  const terms = cases.map(([, args]) => `lasts ours 160 (call ${args})`);
  const counts = list(ask("", "", "", "List ℕ", `[ ${terms.join(", ")} ]`));
  return cases.map(([name, args, kind, literals], n) => {
    const k = Number(counts[n]?.op);
    if (!(0 < k && k < 160)) fail(`no ending for ${args} within 160 moves`);
    const checks = Array(literals).fill("refl").join(", ");
    return `\npub ${name} : Reaches (call ${args}) ${kind}\n${name} = (${k}, ((refl, refl, refl), ${checks}))\n`;
  }).join("");
}
if (fun !== "_gcd") {
  finish(routes() + (fun === "gcd" ? throws() : ""));
  process.exit(0);
}
function explore(state: string, name: string, defs: string, params: string, vars: string, depth: number, skip: number): Node {
  for (;;) {
    const hs = heads.size ? `[ ${[...heads].join(", ")} ]` : "[]";
    const hit = ask(defs, params, vars, "Hit", `scan 500 ${hs} [] ${depth} ${skip} (moved ${skip} (${state}))`);
    const [k, x, y] = hit.args, moves = Number(k?.op);
    if (process.env.TRACE) console.log(name, hit.op, moves, x?.op);
    switch (hit.op) {
      case "test": {
        if (lit(y!) !== undefined) { depth = +x!.op; skip = moves + 1; continue; }
        const t = nice(y!);
        if (t.op !== "cond" || show(t.args[1]!) !== "1" || show(t.args[2]!) !== "0") fail(`unexpected Bool: ${shape(t).slice(0, 300)}`);
        const go = (b: string) => explore(`after_test (moved ${moves} (${state})) ${b}`, name + b[0], defs, params, vars, +x!.op, 0);
        return { state, name, moves, end: { kind: "test", test: t.args[0]!, yes: go("true"), no: go("false") } };
      }
      case "head": {
        const to = +x!.op, slots = list(y!);
        if (slots.length !== slotNames.length) fail("reading slots");
        if (!found.has(to)) found.set(to, { pc: to, slots });
        return { state, name, moves, end: { kind: "head", to, slots } };
      }
      case "leave": return { state, name, moves, end: { kind: "exit", value: x! } };
      default: return fail(`${name}, after ${moves} moves: ${hit.op}`);
    }
  }
}
const entry = explore(entryState, "s", "", entryParams, entryVars, 0, 0);
for (let done = 0; done < found.size; done++) {
  const h = [...found.values()][done]!;
  h.tree = explore(`at${h.pc} w ${headVars(h)}`, "s", atDef(h), headParams(h), `w ${headVars(h)}`, 1, 1);
}

// ---- the text
const all = [...found.values()];
const jump = (e: End & { kind: "head" }, w: string, cs: string) => { const h = found.get(e.to)!; const nums = e.slots.flatMap((s, n) => isBits(h.slots[n]!) ? [show(nice(s.args[0]!.args[1]!), true)] : []);
  const rest = e.slots.flatMap((s, n) => h.slots[n]!.op !== "none" ? [] : [s.op === "none" ? "none" : s.args.length ? `(some (${value(s.args[0]!)}))` : s.op]);
  return { nums, rest, text: `at${e.to} ${w} ${[...nums, ...rest].join(" ")} ${cs}` }; };
const plain = (n: Node, fuel: string): string => n.end.kind === "test" ? `cond (${show(n.end.test)}) ${wrap(plain(n.end.yes, fuel))} ${wrap(plain(n.end.no, fuel))}`
  : n.end.kind === "exit" ? `some (${value(n.end.value)})` : `from${n.end.to} ${fuel} ${jump(n.end, "w", "").nums.join(" ")}`;
const wrap = (s: string) => `(${s})`;
const leaves = (n: Node, way: { node: Node; yes: boolean }[] = []): { node: Node; way: { node: Node; yes: boolean }[] }[] =>
  n.end.kind === "test" ? [...leaves(n.end.yes, [...way, { node: n, yes: true }]), ...leaves(n.end.no, [...way, { node: n, yes: false }])] : [{ node: n, way }];
const total = (l: { node: Node; way: { node: Node; yes: boolean }[] }) => l.way.reduce((a, s) => a + s.node.moves + 1, 0) + l.node.moves + (l.node.end.kind === "exit" ? 1 : 0);
const walk = (n: Node, f: (n: Node) => void) => { f(n); if (n.end.kind === "test") { walk(n.end.yes, f); walk(n.end.no, f); } };
const facts = (way: { node: Node; yes: boolean }[]) => way.map(s => `${show((s.node.end as any).test)} ≡ ${s.yes} → `).join("");
// the states of a tree and the steps between them, then one lemma for each path
function tree(root: Node, params: string, start: string, back: { params: string; vars: string } | undefined, tag: string): string {
  let out = `mod _ ${params} where\n  abbrev ${tag}s : State\n  ${tag}s = ${start}\n`;
  walk(root, n => { if (n.end.kind === "test") for (const [b, m] of [["true", n.end.yes], ["false", n.end.no]] as const) {
    out += `  abbrev ${tag}${m.name} : State\n  ${tag}${m.name} = after_test (moved ${n.moves} ${tag}${n.name}) ${b}\n`;
    out += `  to_${tag}${m.name} : ${show(n.end.test)} ≡ ${b} → moved ${n.moves + 1} ${tag}${n.name} ≡ ${tag}${m.name}\n  to_${tag}${m.name} e = ap (after_test (moved ${n.moves} ${tag}${n.name})) e\n`; } });
  const chain = (l: ReturnType<typeof leaves>[0], call: string, last: string) => {
    let left = total(l);
    const parts = l.way.map((s, n) => {
      const k = s.node.moves + 1;
      left -= k;
      const to = s.yes ? (s.node.end as any).yes : (s.node.end as any).no;
      return `together ${k} ${left} (${tag}${s.node.name}${call}) (${tag}${to.name}${call}) (to_${tag}${to.name}${call} e${n + 1}) (`;
    });
    return parts.join("\n    ") + last + ")".repeat(parts.length);
  };
  const es = (l: ReturnType<typeof leaves>[0]) => l.way.map((_, n) => ` e${n + 1}`).join("");
  let exits = "";
  for (const l of leaves(root)) {
    const e = l.node.end, name = `${tag}path_${l.node.name}`;
    if (e.kind === "head") {
      const target = jump(e, tag === "e_" ? `(inside w g ${args0.join(" ")})` : "w", `(vals_of ${N} (moved ${l.node.moves} ${tag}${l.node.name}))`).text;
      out += `  ${tag}end_${l.node.name} : moved ${l.node.moves} ${tag}${l.node.name} ≡ ${target}\n  ${tag}end_${l.node.name} = refl\n`;
      out += `  pub ${name} : ${facts(l.way)}moved ${total(l)} ${tag}s ≡ ${target}\n  ${name}${es(l)} = ${chain(l, "", `${tag}end_${l.node.name}`)}\n`;
    } else if (e.kind === "exit") {
      const inner = back ? ` ${back.vars}` : "", body = `${name} : ${facts(l.way)}moved ${total(l)} ${back ? wrap(`${tag}s${inner}`) : `${tag}s`} ≡ got_back w g (${value(e.value)})\n  ${name}${es(l)} = ${chain(l, inner, `${tag}end_${l.node.name}`)}\n`;
      const end = `  ${tag}end_${l.node.name} : moved ${l.node.moves + 1} ${back ? wrap(`${tag}${l.node.name}${inner}`) : `${tag}${l.node.name}`} ≡ got_back w g (${value(e.value)})\n  ${tag}end_${l.node.name} = refl\n`;
      if (back) exits += `${end}  pub ${body}`; else out += `${end}  pub ${body}`;
    }
  }
  return out + (exits ? `mod _ ${back!.params} where\n${exits}` : "");
}
// the theorem's proof: the plain function's own tests, once more
function follow(n: Node, tag: string, call: string, exitCall: string, w: string, start: string, h = 0, es: number[] = [], rec = "f"): string {
  const e = n.end;
  if (e.kind === "test") return `split (${show(e.test)}) ${wrap(plain(e.yes, rec))} ${wrap(plain(e.no, rec))} v\n    (λ e${h + 1} h${h + 1}. ${follow(e.yes, tag, call, exitCall, w, start, h + 1, [...es, h + 1], rec)})\n    (λ e${h + 1} h${h + 1}. ${follow(e.no, tag, call, exitCall, w, start, h + 1, [...es, h + 1], rec)})\n    h${h || ""}`;
  const k = tot.get(n)!, facts_ = es.map(x => ` e${x}`).join("");
  if (e.kind === "exit") return `ended w g v (${value(e.value)}) ${k} ${wrap(start)} (${tag}path_${n.name} ${exitCall}${facts_}) h${h || ""}`;
  const cs = `(vals_of ${N} (moved ${n.moves} (${tag}${n.name} ${call})))`, j = jump(e, w, cs);
  return `joined w g v ${k} ${wrap(start)} (${j.text}) (${tag}path_${n.name} ${call}${facts_}) (from${e.to}_is ${rec} w g ${args0.join(" ")} ${[...j.nums, ...j.rest].join(" ")} ${cs} v h${h || ""})`;
}
const tot = new Map<Node, number>();
for (const r of [entry, ...all.map(h => h.tree!)]) for (const l of leaves(r)) tot.set(l.node, total(l));
const block = (parts: string[], open = false) => parts.length > 1 ? `${open ? "abbrev " : ""}mutual\n${parts.join("\n").split("\n").map(l => l && `  ${l}`).join("\n")}` : parts.join("\n");
const inside = `(inside w g ${args0.join(" ")})`;
let body = `-- ---- The plain function

${block(all.map(h => `${all.length > 1 ? "" : "abbrev "}pub from${h.pc} : ℕ → (${known(h).join(" ")} : ℕ) → Option Val\nfrom${h.pc} zero ${known(h).join(" ")} = none\nfrom${h.pc} (suc f) ${known(h).join(" ")} = ${plain(h.tree!, "f")}\n`), true)}
-- **What \`${fun}\` computes, with fuel:** \`none\` if the fuel is too little
abbrev pub plain : ℕ → (${args0.join(" ")} : ℕ) → Option Val
plain f ${args0.join(" ")} = ${plain(entry, "f")}

-- ---- The machine at the loops' heads, and its paths from there

abbrev pub inside : ${entryParams} → Rest
inside ${entryVars} = rest_of (moved 1 (${entryState}))
${all.map(atDef).join("")}
${all.map(h => tree(h.tree!, headParams(h), `at${h.pc} w ${headVars(h)}`, { params: `${entryParams} ${headParams(h, "").trim()}`, vars: `${inside} ${headVars(h)}` }, `l${h.pc}_`)).join("\n")}
${tree(entry, entryParams, entryState, undefined, "e_")}
-- ---- The machine computes the plain function

${block(all.map(h => { const start = `at${h.pc} ${inside} ${headVars(h)}`;
  return `pub from${h.pc}_is : (f : ℕ) ${entryParams} ${headParams(h, "").trim()} (v : Val) → from${h.pc} f ${known(h).join(" ")} ≡ some v → Back w g v (${start})\nfrom${h.pc}_is zero ${entryVars} ${headVars(h)} v h = no_fuel v h\nfrom${h.pc}_is (suc f) ${entryVars} ${headVars(h)} v h = ${follow(h.tree!, `l${h.pc}_`, `${inside} ${headVars(h)}`, `${entryVars} ${headVars(h)}`, inside, start)}\n`; }))}
-- **Whatever the plain function gives, the machine gives,** called from any frame, with any heap, and leaves all else as it was.
pub computed : (f : ℕ) ${entryParams} (v : Val) → plain f ${args0.join(" ")} ≡ some v → Back w g v (${entryState})
computed f ${entryVars} v h = ${follow(entry, "e_", entryVars, entryVars, inside, entryState)}
`;
finish(body);
function finish(body: string) {
  body = body.replace(/(?<=\S) {2,}/g, " ").replace(/^  (?:pub )?((?:path_|end_|to_|\w+_end_)\w+) : (.*)$/gm, (line, _, sig) => {
    const open = words.filter(w => sig.includes(w + " "));
    return open.length ? line + "\n  unfolding " + open.join(" ") + (open.some(w => w === "sle" || w === "slt") ? " up" : "") + (open.some(w => w === "flipsign" || w === "ashr") ? " below_zero" : "") + (open.includes("flipsign") && !open.includes("neg") ? " neg" : "") : line;
});
  writeFileSync(file, `-- Written by base/flatten.ts from the lowered code of \`${fun}\` and the definition's own runs. No line is by hand.\n${uses(body)}\n\n${body}`);
  const check = Bun.spawnSync(["nice", "-n", "19", antt, "check", "-j", "2", "--process-memory", "4GiB", file], { cwd: here });
  if (check.exitCode) fail(check.stderr.toString().slice(0, 1600));
  finished = true;
  console.log(`${fun}: ${N} statements, ${heads.size} loop(s), ${asked} questions, ${((performance.now() - began) / 1000).toFixed(1)} s`);
}
for (const [n, t] of [["entry", entry], ...all.map(h => [`from ${h.pc}`, h.tree!])] as [string, Node][]) for (const l of leaves(t)) console.log(`  ${n}: ${l.way.map(s => `${s.yes ? "" : "not "}${show((s.node.end as any).test)}`).join(", ") || "always"}: ${total(l)} moves to ${l.node.end.kind === "head" ? `statement ${l.node.end.to}` : "the caller"}`);
