// bun flatten.ts FUNCTION NAME       such as: bun flatten.ts gcds Gcds
// Writes src/NAME.antt for a function of programs.jl that takes `Int`s: a plain function, `plain fuel arguments`, in which no machine is left, and
// the proof that the machine computes it, called from any frame and with any heap. It knows the lowered code and asks the checker for the rest:
// it runs the definition from the function's beginning, and from the head of each loop, with unknown numbers. Where a test is unknown, it goes both ways.
// It stops where the definition asks something else of an unknown: a cell of an object, or whether to throw.
import { readFileSync, writeFileSync } from "fs";
const [fun, mod] = process.argv.slice(2) as [string, string];
const here = import.meta.dir, file = `${here}/src/${mod}.antt`, began = performance.now();
const antt = process.env.ANTT ?? `${process.env.HOME}/.local/share/rattle-toolchains/3237c149/antt`;
const fail = (why: string): never => { console.error(`stops: ${why}`); process.exit(1); };

// ---- the lowered code, from the image
const image = readFileSync(`${here}/src/ProgramsImage.antt`, "utf8");
const number = +(new RegExp(`^typeof⟨${fun}⟩ = named (\\d+) empty`, "m").exec(image)?.[1] ?? fail(`no function ${fun}`));
const text = image.slice(image.search(new RegExp(`^${fun}‹programs·jl:\\d+› = record`, "m"))).split("\n\n")[0]!;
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
    if (lit(y) !== undefined && lit(y)! > B63) return { op: "sub", args: [x, atom(String(B64 - lit(y)!))] };
    if (y.op === "◌-◌" && lit(y.args[0]!) === B64) return { op: "sub", args: [x, y.args[1]!] };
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

const lib = readFileSync(`${here}/src/Lib.antt`, "utf8"); if (!lib.includes(`pub mod ${mod}\n`)) writeFileSync(`${here}/src/Lib.antt`, `${lib}pub mod ${mod}\n`);

// ---- asking the checker
const uses = (body: string) => { const has = (n: string) => new RegExp(`(^|[\\s(\\[])${n.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}($|[\\s)\\],.])`, "m").test(body);
  const all: [string, string[]][] = [
    ["Prim.Native.Nat", ["bit_and", "bit_or", "bit_xor", "suc", "zero", "ℕ"]], ["Prim.Native.Nat", ["◌%◌", "◌*◌", "◌+◌", "◌-◌", "◌/◌", "◌^◌"]], ["native.Bool", ["eqb", "leb", "ltb"]], ["std.Bool", ["Bool", "cond", "false", "true"]],
    ["std.List", ["List", "[]", "◌∷◌"]], ["std.Option", ["Option", "none", "some"]], ["std.Path", ["ap", "refl", "◌∙◌", "◌≡◌"]], ["julia.Bits", ["lifted"]],
    ["julia.Calls", ["Next"]], ["julia.State", ["Cell", "Frame", "State", "Val", "bits", "empty", "named", "struct"]], ["julia.Verbs", ["Do"]], ["unknown.Common", ["add", "at_most", "fn", "i", "less", "moved", "sub"]],
    ["unknown.Flat", ["Back", "ended", "joined", "no_fuel", "split"]], ["unknown.Local", ["Cells", "Rest", "body_of", "calls", "cells", "got_back", "rest_of", "state_at", "vals_of"]],
    ["unknown.Reads", ["after_test", "next_verb", "places", "slots_of"]]];
  const m = new Map<string, string[]>();
  for (const [from, names] of all) for (const n of names) { const op = /^◌(.*)◌$/.exec(n); if (n === "[]" || n === "◌∷◌" ? body.includes("[") : op ? body.includes(` ${op[1]} `) : has(n)) m.set(from, [...(m.get(from) ?? []), n]); }
  return [...m].map(([from, ns]) => `from ${from} use ${ns.join(", ")}`).join("\n"); };
let asked = 0;
async function ask(defs: string, params: string, vars: string, type: string, es: string[]): Promise<string[]> {
  const body = `${defs}\n${es.map((e, n) => `abbrev q${n} : ${params} → ${type}\nq${n} ${vars} = ${e}`).join("\n")}\n`;
  writeFileSync(file, `${uses(body)}\n${body}`);
  const check = Bun.spawnSync(["nice", "-n", "19", antt, "check", file], { cwd: here });
  if (check.exitCode) fail(`a question was refused: ${check.stderr.toString().slice(0, 1500)}${check.stdout.toString().slice(0, 500)}`);
  const out: string[] = Array(es.length); let next = 0; asked += es.length;
  await Promise.all([0, 1, 2, 3].map(async () => { while (next < es.length) { const n = next++; const p = Bun.spawn(["nice", "-n", "19", antt, "nf", file, `q${n}`], { cwd: here, stderr: "ignore" }); out[n] = (await new Response(p.stdout).text()).trim().replace(/^λ [^.]*\. /, ""); } }));
  return out;
}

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
const atDef = (h: Head) => `abbrev pub at${h.pc} : ${headParams(h)} → State\nat${h.pc} w ${headVars(h)} = state_at w (body_of ${number}) ${h.pc} [ ${slotText(h)} ] (cells ${N} c)\n`;
const entryParams = `(w : Rest) (g : Frame) (${args0.join(" ")} : ℕ)`, entryVars = `w g ${args0.join(" ")}`;
const entryState = `calls w g (fn ${number}) [ ${args0.map(a => `i ${a}`).join(", ")} ]`;

function list(t: T): T[] { const out: T[] = []; while (t.op === "∷") { out.push(t.args[0]!); t = t.args[1]!; } return out; }
async function explore(state: string, name: string, defs: string, params: string, vars: string, depth: number, first: boolean): Promise<Node> {
  for (let from = 0; from < 400; from += 8) {
    const ks = Array.from({ length: 8 }, (_, n) => from + n);
    const verbs = await ask(defs, params, vars, "Do Next", ks.map(k => `next_verb (moved ${k} (${state}))`));
    const at = await ask(defs, params, vars, "List ℕ", ks.map(k => `places (moved ${k} (${state}))`));
    for (const k of ks) {
      const verb = verbs[k - from]!, pcs = at[k - from]!.split(/\(?elim/)[0]!.split(" ∷ ").filter(s => s.trim()), here_ = pcs.length - depth;  // how many frames of the function's own
      if (here_ === 1 && (k > 0 || !first) && heads.has(+pcs[0]!) ) {
        const slots = list(parse((await ask(defs, params, vars, "List Cell", [`slots_of (moved ${k} (${state}))`]))[0]!));
        const to = +pcs[0]!;
        if (!found.has(to)) found.set(to, { pc: to, slots });
        found.get(to)!.slots.forEach((s, n) => { if (s.op !== "none" && shape(s).replace(/,.*/s, "") !== shape(slots[n]!).replace(/,.*/s, "")) fail(`slot ${n + 1} changes its type`); });
        return { state, name, moves: k, end: { kind: "head", to, slots } };
      }
      const returns = /^\S*give \(\S*returns ([\s\S]*)\)$/.exec(verb);
      if (returns && here_ === 1) return { state, name, moves: k, end: { kind: "exit", value: parse(returns[1]!) } };
      const test = /^\S*give \(\S*gives (\(\S*bits \(\S*named 12 \S*empty\) \([\s\S]*)\)$/.exec(verb);
      if (test && /elim/.test(verb)) {
        const t = nice(parse(test[1]!)).args[1]!;
        if (t.op !== "cond" || show(t.args[1]!) !== "1" || show(t.args[2]!) !== "0") fail(`a Bool that the script can't read: ${shape(t)}`);
        const go = (b: string) => explore(`after_test (moved ${k} (${state})) ${b}`, name + b[0], defs, params, vars, depth, false);
        return { state, name, moves: k, end: { kind: "test", test: t.args[0]!, yes: await go("true"), no: await go("false") } };
      }
      if (!/^\S*give /.test(verb)) fail(`at ${state.slice(0, 60)}, move ${k}: ${verb.slice(0, 200)}`);
    }
  }
  return fail("no end within 400 moves");
}
const entry = await explore(entryState, "s", "", entryParams, entryVars, 1, true);
for (let done = 0; done < found.size; done++) {
  const h = [...found.values()][done]!;
  h.tree = await explore(`at${h.pc} w ${headVars(h)}`, "s", atDef(h), headParams(h), `w ${headVars(h)}`, 0, true);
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
  const chain = (l: ReturnType<typeof leaves>[0], call: string, last: string) => { let left = total(l); const parts = l.way.map((s, n) => { left -= s.node.moves + 1; const to = s.yes ? (s.node.end as any).yes : (s.node.end as any).no; return `ap (moved ${left}) (to_${tag}${to.name}${call} e${n + 1})`; }); return [...parts, last].join(" ∙ "); };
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
writeFileSync(file, `-- Written by flatten.ts from the lowered code of \`${fun}\` and the definition's own runs. No line is by hand.\n${uses(body)}\n\n${body}`);
console.log(`${fun}: ${N} statements, ${all.length} loop(s), ${asked} questions, ${((performance.now() - began) / 1000).toFixed(1)} s`);
for (const [n, t] of [["entry", entry], ...all.map(h => [`from ${h.pc}`, h.tree!])] as [string, Node][]) for (const l of leaves(t)) console.log(`  ${n}: ${l.way.map(s => `${s.yes ? "" : "not "}${show((s.node.end as any).test)}`).join(", ") || "always"}: ${total(l)} moves to ${l.node.end.kind === "head" ? `statement ${l.node.end.to}` : "the caller"}`);
