#!/usr/bin/env bun
/**
 * The test ladder's tool (#977, #1021; ADR 0005): where each crate's checks stand, the order to work in,
 * and the pass that moves runner checks up to proofs.
 *
 *     bun tools/typescript/src/ladder.ts order               crates bottom-up, each with what it blocks
 *     bun tools/typescript/src/ladder.ts rungs               checks by rung, per crate
 *     bun tools/typescript/src/ladder.ts prove-up FILE...    try each runner check as prove_that!/prove_true!
 *     bun tools/typescript/src/ladder.ts fix-imports FILE... each file's `use expect::{…}` names what it uses
 *     bun tools/typescript/src/ladder.ts unmark-panics CRATE  drop the test marks `panics_only_if { ⊤ }` the build doesn't need
 *     bun tools/typescript/src/ladder.ts unmark-partial CRATE [--lib]  drop `#[partial]` from test helpers (and with
 *                                                         --lib, library functions) the build proves total
 *     bun tools/typescript/src/ladder.ts chase PASS [--lib]   a pass over every crate, in `order`'s order: after a
 *                                                         feature breaks totality along the spine, chase it back up
 *     bun tools/typescript/src/ladder.ts strict CRATE         climb partial runner bodies to `check` where they prove
 *     bun tools/typescript/src/ladder.ts split CRATE          split partial tests into a strict body and a partial one
 *
 * The rewriting passes are in `ladder_passes.ts`: each keeps every check and every literal line, and
 * restores the files on any failure. CRATE is the crate's package (`crates/verne/ir`).
 *
 * **order** reads every crate's Bazel deps and lists the crates so that each comes after what it depends
 * on; within a layer, a crate that more crates depend on (transitively) comes first, since a contract or a
 * proof there unblocks the most. A pass that works bottom-up (prove-up, the tightening review's marks,
 * totality) takes its crates in this order.
 *
 * **prove-up** tries each runner check on a line of its own (`expect_that_pure!(log, x, m);`,
 * `expect_true_pure!(log, c);`, `verify_that_pure!(x, m)?;`, `verify_true_pure!(c)?;`) as `prove_that!(x, m);`
 * or `prove_true!(c);`. It builds each file's crate, sends back each claim whose goal the build names (by
 * the file and line of its goal), and repeats until the build passes. Every other failure restores the
 * files. The files' crates are taken in `order`'s order.
 */
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { drive, dropPanicMarks, dropPartialMarks, markPartial, restoreFn, splitPass, toStrict } from "./ladder_passes.ts";

// ---- Crates and their dependencies

export type Crate = { pkg: string; name: string; deps: string[] };

/** A package's rattle_library or rattle_binary: its name and the packages it depends on. */
export function parseBuild(pkg: string, text: string): Crate | null {
  const rule = /rattle_(library|binary)\(\s*name\s*=\s*"([^"]+)"/.exec(text);
  if (!rule) return null;
  const deps = new Set<string>();
  const block = /\bdeps\s*=\s*\[([^\]]*)\]/.exec(text.slice(rule.index));
  for (const m of (block?.[1] ?? "").matchAll(/"\/\/([^":]+)(?::[^"]*)?"/g)) {
    if (m[1] !== undefined && m[1] !== pkg) deps.add(m[1]);
  }
  return { pkg, name: rule[2] ?? "", deps: [...deps].sort() };
}

function git(args: string[]): string {
  return spawnSync("git", args, { encoding: "utf8" }).stdout;
}

export function crates(): Crate[] {
  const out: Crate[] = [];
  for (const build of git(["ls-files", "*BUILD.bazel"]).split("\n").filter(Boolean)) {
    const pkg = dirname(build);
    if (!pkg.startsWith("crates/") && !pkg.startsWith("tests/")) continue;
    if (!existsSync(join(pkg, "src"))) continue;
    const c = parseBuild(pkg, readFileSync(build, "utf8"));
    if (c) out.push(c);
  }
  return out;
}

export type Ordered = { crate: Crate; layer: number; blocks: number };

/**
 * The crates bottom-up: a crate's layer is one more than its deepest dependency's (a leaf is layer 0), and
 * within a layer the one that more crates depend on, transitively, comes first.
 */
export function order(all: Crate[]): Ordered[] {
  const byPkg = new Map(all.map((c) => [c.pkg, c]));
  const layer = new Map<string, number>();
  const layerOf = (pkg: string, seen: Set<string>): number => {
    const known = layer.get(pkg);
    if (known !== undefined) return known;
    if (seen.has(pkg)) return 0; // a cycle: Bazel refuses one, so this is a parse quirk
    seen.add(pkg);
    const deps = (byPkg.get(pkg)?.deps ?? []).filter((d) => byPkg.has(d));
    const l = deps.length === 0 ? 0 : 1 + Math.max(...deps.map((d) => layerOf(d, seen)));
    layer.set(pkg, l);
    return l;
  };
  const dependents = new Map<string, Set<string>>(all.map((c) => [c.pkg, new Set<string>()]));
  for (const c of all) for (const d of c.deps) dependents.get(d)?.add(c.pkg);
  const blocks = (pkg: string): number => {
    const seen = new Set<string>();
    const stack = [...(dependents.get(pkg) ?? [])];
    while (stack.length > 0) {
      const p = stack.pop() as string;
      if (seen.has(p)) continue;
      seen.add(p);
      stack.push(...(dependents.get(p) ?? []));
    }
    return seen.size;
  };
  return all
    .map((crate) => ({ crate, layer: layerOf(crate.pkg, new Set()), blocks: blocks(crate.pkg) }))
    .sort((a, b) => a.layer - b.layer || b.blocks - a.blocks || a.crate.pkg.localeCompare(b.crate.pkg));
}

/** The crate whose package holds `file`: the nearest enclosing package with a crate. */
export function crateOf(file: string, all: Crate[]): Crate | undefined {
  return all
    .filter((c) => file.startsWith(c.pkg + "/"))
    .sort((a, b) => b.pkg.length - a.pkg.length)[0];
}

// ---- The rungs

export const RUNGS: [string, RegExp][] = [
  ["assert!", /(?<![\p{L}\p{N}_!])assert(_eq)?!\(/gu],
  ["_panics", /(?<![\p{L}\p{N}_])assert_(that|fails)_panics!\(/gu],
  ["_io", /(?<![\p{L}\p{N}_])expect_(that|true|fails)_io!\(/gu],
  ["_why", /(?<![\p{L}\p{N}_])verify_that_why!\(/gu],
  ["_pure", /(?<![\p{L}\p{N}_])(verify|expect)_(that|true|fails)_pure!\(/gu],
  ["prove_", /(?<![\p{L}\p{N}_])prove_(that|true|fails)!\(/gu],
  ["body~", /(?<![\p{L}\p{N}_])(check_partial|check_types_partial)\(/gu],
  ["body", /(?:\.check\(\||(?<![\p{L}\p{N}_])check_types\()/gu],
];

export function countRungs(text: string): number[] {
  return RUNGS.map(([, re]) => [...text.matchAll(re)].length);
}

/** The strict runner bodies in `text` that hold no check (only setup and `Ok(())`). */
export function emptyStrict(text: string): number {
  let n = 0;
  const head = /\.check\(\|[^|]*\|\s*-> Result<\(\), Failure>\s*\n\s*total_if \{ ⊤ \}\s*\n\s*\{/g;
  for (const m of text.matchAll(head)) {
    let depth = 1;
    let i = (m.index ?? 0) + m[0].length;
    const start = i;
    for (; i < text.length && depth > 0; i++) {
      if (text[i] === "{") depth++;
      else if (text[i] === "}") depth--;
    }
    const body = text.slice(start, i);
    // a check, or the log handed to a helper that checks (judged(log, …), runs_as(log, …))
    if (!/(expect|verify)_\w+_pure!|prove_\w+!|\.expect\(|check_\w*pure\(|\blog\b|\binner\b/.test(body)) n++;
  }
  return n;
}

// ---- Calls, with balanced arguments

/** The top-level argument texts of the call whose `(` is at `open`, and the index after its `)`. */
export function callArgs(text: string, open: number): [string[], number] | null {
  let depth = 0;
  let start = open + 1;
  const out: string[] = [];
  let quote: string | null = null;
  for (let i = open; i < text.length; i++) {
    const c = text[i];
    if (quote !== null) {
      if (c === "\\") { i++; continue; }
      if (c === quote) quote = null;
      continue;
    }
    if (c === '"') { quote = c; continue; }
    if (c === "'" && /^'(\\.|[^\\'])'/.test(text.slice(i, i + 4))) { i += text[i + 1] === "\\" ? 3 : 2; continue; }
    if (c === "(" || c === "[" || c === "{") depth++;
    else if (c === ")" || c === "]" || c === "}") {
      depth--;
      if (depth === 0) { out.push(text.slice(start, i)); return [out, i + 1]; }
    } else if (c === "," && depth === 1) { out.push(text.slice(start, i)); start = i + 1; }
  }
  return null;
}

/** A runner check on a line of its own, as its proved form; null if the line isn't one. */
export function proved(line: string): string | null {
  const m = /^(\s*)(expect_that_pure|expect_true_pure|verify_that_pure|verify_true_pure)!\(/.exec(line);
  if (!m) return null;
  const call = callArgs(line, m[0].length - 1);
  if (!call) return null;
  let [args, end] = call;
  args = args.map((a) => a.trim()).filter(Boolean);
  const rest = line.slice(end).trim();
  if ((m[2] ?? "").startsWith("expect")) {
    if (rest !== ";") return null;
    args = args.slice(1);
  } else if (rest !== "?;") return null;
  const ind = m[1] ?? "";
  if (args.length === 2) return `${ind}prove_that!(${args[0]}, ${args[1]});`;
  if (args.length === 1) return `${ind}prove_true!(${args[0]});`;
  return null;
}

// ---- Building, and the goals that name a file's lines

const ANSI = /\x1b\[[0-9;]*m/g;

/** For each file, the lines of the proved claims the build couldn't prove. */
export function unproved(output: string): Map<string, Set<number>> {
  const out = new Map<string, Set<number>>();
  let file: string | null = null;
  for (const line of output.replace(ANSI, "").split("\n")) {
    const at = /^\s*-->\s+([^:\s]+):\d+:\d+/.exec(line);
    if (at) { file = at[1] ?? null; continue; }
    const goal = /goal prove_(?:that|true|fails)!prove_that[-\d]*-requires, line (\d+)/.exec(line);
    if (goal && file !== null) {
      const set = out.get(file) ?? new Set<number>();
      set.add(Number(goal[1]));
      out.set(file, set);
    }
  }
  return out;
}

function build(crate: Crate): { ok: boolean; output: string } {
  const r = spawnSync("bazel", ["build", `//${crate.pkg}:${crate.name}`], { encoding: "utf8", maxBuffer: 1 << 28 });
  const output = (r.stdout ?? "") + (r.stderr ?? "");
  return { ok: r.status === 0 && !output.includes("did NOT complete"), output };
}

export function proveUp(files: string[], rounds = 30): number {
  const all = crates();
  const rank = new Map(order(all).map((o, i) => [o.crate.pkg, i]));
  const groups = new Map<string, { crate: Crate; files: string[] }>();
  for (const f of files) {
    const c = crateOf(f, all);
    if (!c) { console.error(`${f}: no crate holds it`); return 1; }
    const g = groups.get(c.pkg) ?? { crate: c, files: [] };
    g.files.push(f);
    groups.set(c.pkg, g);
  }
  let status = 0;
  for (const g of [...groups.values()].sort((a, b) => (rank.get(a.crate.pkg) ?? 0) - (rank.get(b.crate.pkg) ?? 0))) {
    const original = new Map<string, string>(g.files.map((f) => [f, readFileSync(f, "utf8")]));
    const tried = new Map<string, Map<number, string>>(); // file → line → its runner form
    for (const f of g.files) {
      const lines = (original.get(f) as string).split("\n");
      const changed = new Map<number, string>();
      lines.forEach((l, i) => {
        const p = proved(l);
        if (p !== null) { changed.set(i + 1, l); lines[i] = p; }
      });
      tried.set(f, changed);
      writeFileSync(f, lines.join("\n"));
    }
    const restore = (why: string) => {
      for (const [f, text] of original) writeFileSync(f, text);
      console.log(`${g.crate.pkg}: ${why}; restored`);
      status = 1;
    };
    let done = false;
    for (let round = 0; round < rounds && !done; round++) {
      const { ok, output } = build(g.crate);
      if (ok) { done = true; break; }
      const bad = unproved(output);
      let sent = 0;
      for (const [f, ls] of bad) {
        const changed = tried.get(f);
        if (!changed) continue;
        const lines = readFileSync(f, "utf8").split("\n");
        for (const n of ls) {
          const back = changed.get(n);
          if (back !== undefined) { lines[n - 1] = back; changed.delete(n); sent++; }
        }
        writeFileSync(f, lines.join("\n"));
      }
      if (sent === 0) { restore("the build fails for another reason"); break; }
    }
    if (!done && status === 0) restore(`still failing after ${rounds} rounds`);
    if (done) {
      const n = [...tried.values()].reduce((s, m) => s + m.size, 0);
      console.log(`${g.crate.pkg}: ${n} claim(s) proved at build`);
    }
  }
  return status;
}

// ---- Imports

const CHECKS = ["verify_that_pure", "verify_that_why", "expect_that_pure", "expect_that_io", "assert_that_panics",
  "verify_true_pure", "expect_true_pure", "expect_true_io", "prove_that", "prove_true", "verify_fails_pure",
  "expect_fails_pure", "expect_fails_io", "assert_fails_panics", "prove_fails"];
const TYPES = ["Env", "Failure", "Log", "Rng", "Recorder"];

/** `text` with its first `use expect::{…}` naming the checks and runner types the rest uses, no others. */
export function fixImports(text: string): string {
  const m = /^(\s*)use expect::\{([^}]*)\};/m.exec(text);
  if (!m) return text;
  const rest = text.slice(0, m.index) + text.slice(m.index + m[0].length);
  const names = (m[2] ?? "").split(",").map((n) => n.trim()).filter(Boolean);
  const keep = names.filter((n) => !CHECKS.includes(n) && !TYPES.includes(n));
  const testkit = /use testkit::\{([^}]*)\};/.exec(rest);
  const have = new Set((testkit?.[1] ?? "").split(",").map((n) => n.trim()));
  const used = [
    ...CHECKS.filter((c) => new RegExp(`(?<![\\p{L}\\p{N}_])${c}!\\(`, "u").test(rest)),
    ...TYPES.filter((t) => new RegExp(`\\b${t}\\b`).test(rest) && !have.has(t)),
  ];
  return text.slice(0, m.index) + `${m[1]}use expect::{${[...keep, ...used].join(", ")}};` + text.slice(m.index + m[0].length);
}

// ---- The command line

export function main(argv: string[]): number {
  const [cmd, ...rest] = argv;
  if (cmd === "order") {
    console.log("layer  blocks  crate");
    for (const o of order(crates())) console.log(`${String(o.layer).padStart(5)}  ${String(o.blocks).padStart(6)}  ${o.crate.pkg}`);
    return 0;
  }
  if (cmd === "rungs") {
    const all = crates();
    const totals = new Map<string, number[]>();
    for (const f of git(["ls-files", "*.rt"]).split("\n").filter(Boolean)) {
      const c = crateOf(f, all);
      if (!c) continue;
      const counts = countRungs(readFileSync(f, "utf8"));
      const t = totals.get(c.pkg) ?? RUNGS.map(() => 0);
      counts.forEach((n, i) => (t[i] = (t[i] ?? 0) + n));
      totals.set(c.pkg, t);
    }
    console.log(["crate".padEnd(34), ...RUNGS.map(([r]) => r.padStart(8))].join(" "));
    const sum = RUNGS.map(() => 0);
    for (const o of order(all)) {
      const t = totals.get(o.crate.pkg);
      if (!t || t.every((n) => n === 0)) continue;
      t.forEach((n, i) => (sum[i] = (sum[i] ?? 0) + n));
      console.log([o.crate.pkg.padEnd(34), ...t.map((n) => String(n).padStart(8))].join(" "));
    }
    console.log(["total".padEnd(34), ...sum.map((n) => String(n).padStart(8))].join(" "));
    // A strict body that holds no check counts as one but proves nothing: a split left behind.
    let empty = 0;
    for (const f of git(["ls-files", "*.rt"]).split("\n").filter(Boolean)) empty += emptyStrict(readFileSync(f, "utf8"));
    if (empty > 0) console.log(`warning: ${empty} strict bod${empty === 1 ? "y holds" : "ies hold"} no check`);
    return 0;
  }
  if (cmd === "prove-up" && rest.length > 0) return proveUp(rest);
  if (cmd === "fix-imports" && rest.length > 0) {
    for (const f of rest) writeFileSync(f, fixImports(readFileSync(f, "utf8")));
    return 0;
  }
  const lib = rest.includes("--lib");
  const args = rest.filter((a) => a !== "--lib");
  if (cmd === "chase" && args.length === 1 && ["unmark-panics", "unmark-partial", "strict", "split"].includes(args[0] ?? "")) {
    let status = 0;
    for (const o of order(crates())) {
      console.log(`== ${o.crate.pkg}`);
      status = Math.max(status, main([args[0] ?? "", o.crate.pkg, ...(lib ? ["--lib"] : [])]));
    }
    return status;
  }
  if (["unmark-panics", "unmark-partial", "strict", "split"].includes(cmd ?? "") && args.length === 1) {
    const crate = crates().find((c) => c.pkg === args[0]?.replace(/\/$/, ""));
    if (!crate) { console.error(`${args[0]}: no crate`); return 2; }
    if (cmd === "split") {
      const r = splitPass(crate);
      if (!r) return 1;
      console.log(`${crate.pkg}: split ${r.split} test(s); given back ${r.back.length}`);
      return 0;
    }
    const pass = cmd === "unmark-panics" ? { rewrite: dropPanicMarks, back: restoreFn }
      : cmd === "unmark-partial" ? { rewrite: (x: string, f: string) => dropPartialMarks(x, f, lib), back: markPartial }
      : { rewrite: (t: string) => toStrict(t), back: restoreFn };
    const r = drive(crate, pass.rewrite, pass.back);
    if (!r) return 1;
    console.log(`${crate.pkg}: ${r.changed} file(s) changed; given back: ${r.back.join(", ") || "none"}`);
    return 0;
  }
  console.error("usage: ladder.ts order | rungs | prove-up FILE... | fix-imports FILE... | unmark-panics CRATE | unmark-partial CRATE | strict CRATE | split CRATE");
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
