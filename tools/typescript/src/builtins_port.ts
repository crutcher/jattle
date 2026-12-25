#!/usr/bin/env bun
/**
 * Ports a layer that added builtins the old way, by hand in eval's five copies, onto the one table (#1766).
 *
 *     bun tools/typescript/src/builtins_port.ts BASE HEAD            what it would do: the rows, and the numbers that move
 *     bun tools/typescript/src/builtins_port.ts BASE HEAD --write    do it in the working tree
 *
 * BASE and HEAD are the layer's merge base and its head, both from before the table (where
 * `specs/Builtins.antt` still writes `abbrev pub table`). Run it in the rebase, with main's files in the
 * working tree. It:
 *
 * 1. reads the old `table`, `fn_names`, `core_op`, `proc_op`, `fn_op` and the driver's `name(k)` at BASE and
 *    at HEAD, and makes a row for each name HEAD's table has that BASE's doesn't: an alias where its
 *    operation already had a name, an intrinsic from 100, and `Core.Intrinsics.` names left out (derived);
 * 2. appends those rows to `builtins.tsv` and reruns the generator (`--write`);
 * 3. gives the numbers each new operation had at HEAD and has now, and with `--write` rewrites them in the
 *    lines the layer added to eval's `src/`, `specs/` and `proofs/` (`o == 58`, `eqb o 58`, a goal's
 *    `-eq58`), printing each line it changed;
 * 4. with `--write`, resolves the conflict blocks in the files the table replaced whose layer side holds
 *    only the old copies' lines (`if k == N`, `return b"…"`, `entry (bytes …)`, `sound-N`, …), keeping main's
 *    side, and names every block it leaves.
 *
 * A key is the name lower-cased where it is an identifier; `--key NAME=KEY` gives one for a name that isn't
 * (`--key '≈=approx'`).
 */
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { cratePath } from "../lib/crate_dirs.ts";
import { ROOT } from "../lib/toolkit.ts";
import { main as generate, parse, TABLE } from "./builtins_table.ts";

const EVAL = cratePath("eval");
const SPEC = `${EVAL}/specs/Builtins.antt`;
const DRIVER = `${EVAL}/driver/src/main.rt`;
const INTRINSIC_PREFIX = "Core.Intrinsics.";

/** What the old copies said at one commit. */
export type Old = {
  entries: { name: string; op: number; prints: boolean; nothrow: boolean; min: number; max: number | null }[];
  fnNames: string[];
  core: (k: number) => boolean;
  proc: (k: number) => boolean;
  fn: (k: number) => boolean;
  fuzz: string[];
};

/** A spec flag's body as a predicate on `k`: the old `eqb k N`, `leb A k && leb k B`, `not (…)` forms. */
export function flagOf(body: string, ops: number): (k: number) => boolean {
  const js = body
    .replaceAll("OPS", String(ops))
    .replace(/eqb k (\d+)/g, "(k === $1)")
    .replace(/leb (\d+) k/g, "($1 <= k)")
    .replace(/leb k (\d+)/g, "(k <= $1)")
    .replaceAll("not ", "!")
    .replaceAll("&&", "&&")
    .replaceAll("||", "||");
  if (!/^[\sk\d()<=!&|]*$/.test(js)) throw new Error(`can't read the flag ${JSON.stringify(body)}`);
  return new Function("k", `return ${js};`) as (k: number) => boolean;
}

export function readOld(spec: string, driver: string): Old {
  const entries = [...spec.matchAll(/entry \(bytes "((?:[^"\\]|\\.)*)"\) (\d+) (true|false) (true|false) (\d+) (none|\(some (\d+)\))/g)].map((m) => ({
    name: m[1]!,
    op: Number(m[2]),
    prints: m[3] === "true",
    nothrow: m[4] === "true",
    min: Number(m[5]),
    max: m[7] === undefined ? null : Number(m[7]),
  }));
  const block = (head: string) => {
    const i = spec.indexOf(`\n${head}`);
    if (i < 0) throw new Error(`no ${head} in the old spec`);
    return spec.slice(i + 1, spec.indexOf("\n\n", i + 1));
  };
  const fnNames = [...block("fn_names =").matchAll(/bytes "((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]!);
  const ops = Number(/OPS = (\d+)/.exec(block("OPS ="))?.[1]);
  const body = (head: string) => block(head).slice(head.length).replace(/^\s*=\s*/, "");
  const fuzz = [...driver.slice(driver.indexOf("fn name(k: u64)"), driver.indexOf("fn intrinsic_name")).matchAll(/\d+ => b"([^"]*)"/g)].map((m) => decodeRattle(m[1]!));
  return { entries, fnNames, core: flagOf(body("core_op k"), ops), proc: flagOf(body("proc_op k"), ops), fn: flagOf(body("fn_op k"), ops), fuzz };
}

/** A Rattle byte string's text. */
export function decodeRattle(s: string): string {
  const bytes: number[] = [];
  for (let i = 0; i < s.length; i++) {
    if (s[i] === "\\" && s[i + 1] === "x") {
      bytes.push(parseInt(s.slice(i + 2, i + 4), 16));
      i += 3;
    } else bytes.push(s.charCodeAt(i));
  }
  return Buffer.from(bytes).toString("utf8");
}

export function keyOf(name: string, given: Map<string, string>): string {
  const k = given.get(name) ?? name.toLowerCase().replace(/!$/, "");
  if (!/^[a-z][a-z0-9_]*$/.test(k)) throw new Error(`no key for ${JSON.stringify(name)}: give one with --key '${name}=KEY'`);
  return k;
}

/** The rows HEAD adds over BASE, as table lines, with each new operation's number at HEAD. */
export function newRows(base: Old, head: Old, keys: Map<string, string>): { lines: string[]; headOps: Map<string, number> } {
  const had = new Set(base.entries.map((e) => e.name));
  const lines: string[] = [];
  const headOps = new Map<string, number>();
  const named = new Map<number, string>();
  for (const e of base.entries) if (!e.name.startsWith(INTRINSIC_PREFIX) && !named.has(e.op)) named.set(e.op, e.name);
  const added = head.entries.filter((e) => !had.has(e.name) && !e.name.startsWith(INTRINSIC_PREFIX));
  // An operation's own row is the one whose name is its function's (`fn_names`); its other names alias it.
  const canonOf = (op: number) => (op < 100 ? head.fnNames[op - 1] : undefined);
  for (const e of added) {
    const own = e.op >= 100 ? !named.has(e.op) : canonOf(e.op) === e.name && !named.has(e.op);
    if (own) named.set(e.op, e.name);
  }
  for (const e of added) {
    const key = keyOf(e.name, keys);
    const target = named.get(e.op);
    let kind: string;
    const flags: string[] = [];
    if (target !== e.name) kind = `=${keyOf(target ?? "?", keys)}`;
    else if (e.op >= 100) kind = "intrinsic";
    else {
      kind = "op";
      headOps.set(key, e.op);
      if (head.core(e.op)) flags.push("core");
      if (head.proc(e.op)) flags.push("proc");
      if (!head.fn(e.op)) flags.push("nofn");
    }
    if (e.op >= 100 && kind === "intrinsic") headOps.set(key, e.op);
    if (head.fuzz.includes(e.name)) flags.push("fuzz");
    lines.push([key, e.name, kind, e.prints, e.nothrow, e.min, e.max ?? "-", flags.join(",") || "-"].join("\t"));
  }
  return { lines, headOps };
}

const git = (...args: string[]) => {
  const r = spawnSync("git", args, { cwd: ROOT, encoding: "utf8", maxBuffer: 1 << 28 });
  if (r.status !== 0) throw new Error(`git ${args.join(" ")}: ${r.stderr.trim()}`);
  return r.stdout;
};
const show = (rev: string, path: string) => git("show", `${rev}:${path}`);

/** Rewrites operation numbers in one line: `o == N`, `k == N`, `eqb o N`, `eqb k N` and a goal's `-eqN`. */
export function renumber(line: string, moved: Map<number, number>): string {
  const sub = (n: string) => String(moved.get(Number(n)) ?? n);
  return line
    .replace(/\b([ok]) == (\d+)\b/g, (_m, v, n) => `${v} == ${sub(n)}`)
    .replace(/\beqb ([ok]) (\d+)\b/g, (_m, v, n) => `eqb ${v} ${sub(n)}`)
    .replace(/-eq(\d+)\b/g, (_m, n) => `-eq${sub(n)}`);
}

/** Lines matching the old copies of the table, which a conflict may drop. */
const OLD_LINE = [
  /^\s*if k == \d+ \{$/,
  /^\s*return b"[^"]*";$/,
  /^\s*if same\(n, b"[^"]*"\) \{$/,
  /^\s*return \d+;$/,
  /^\s*\}$/,
  /^\s*entry \(bytes "[^"]*"\) \d+ .*∷$/,
  /^\s*bytes "[^"]*" ∷$/,
  /^\s*\d+ => b"[^"]*",$/,
  /^(pub )?sound-\d+( :|\s=)/,
  /^unfolding printed_raw call IsOk IsThrown Sound AboveMax$/,
  /^table-sound = /,
  /^OPS = \d+$/,
  /^pub const OPS: u64 = \d+;$/,
  /^\s*$/,
];

/** Resolves conflict blocks whose layer side holds only old-copy lines: main's side is kept. */
export function resolveOld(text: string): { text: string; kept: number; left: number } {
  const out: string[] = [];
  const lines = text.split("\n");
  let kept = 0;
  let left = 0;
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i]!.startsWith("<<<<<<< ")) {
      out.push(lines[i]!);
      continue;
    }
    const start = i;
    const ours: string[] = [];
    const theirs: string[] = [];
    let side: "ours" | "base" | "theirs" = "ours";
    for (i++; i < lines.length && !lines[i]!.startsWith(">>>>>>> "); i++) {
      const l = lines[i]!;
      if (l.startsWith("||||||| ")) side = "base";
      else if (l === "=======") side = "theirs";
      else if (side === "ours") ours.push(l);
      else if (side === "theirs") theirs.push(l);
    }
    // In a rebase, "ours" is main's side and "theirs" the layer's commit.
    if (theirs.every((l) => OLD_LINE.some((r) => r.test(l)))) {
      out.push(...ours);
      kept++;
    } else {
      out.push(...lines.slice(start, i + 1));
      left++;
    }
  }
  return { text: out.join("\n"), kept, left };
}

const PORTED = [
  `${EVAL}/src/builtins.rt`,
  SPEC,
  `${EVAL}/proofs/Table.antt`,
  DRIVER,
  "tools/julia/difftest/eval.jl",
];

export function main(argv: string[]): number {
  const write = argv.includes("--write");
  const keys = new Map<string, string>();
  const pos: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]!;
    if (a === "--write") continue;
    if (a === "--key") {
      const [n, k] = (argv[++i] ?? "").split("=");
      if (!n || !k) throw new Error("--key NAME=KEY");
      keys.set(n, k);
    } else pos.push(a);
  }
  const [baseRev, headRev] = pos;
  if (!baseRev || !headRev) {
    console.error("usage: builtins_port.ts BASE HEAD [--write] [--key NAME=KEY]...");
    return 2;
  }
  const headSpec = show(headRev, SPEC);
  if (!headSpec.includes("\nabbrev pub table :")) {
    console.log(`${headRev} already uses the table: nothing to port`);
    return 0;
  }
  const base = readOld(show(baseRev, SPEC), show(baseRev, DRIVER));
  const head = readOld(headSpec, show(headRev, DRIVER));
  const { lines, headOps } = newRows(base, head, keys);
  if (lines.length === 0) console.log("no new builtins");
  const tablePath = join(ROOT, TABLE);
  const now = readFileSync(tablePath, "utf8");
  const have = new Set(parse(now).map((r) => r.name));
  const fresh = lines.filter((l) => !have.has(l.split("\t")[1]!));
  // Intrinsic rows go at the end; an op row goes before the first intrinsic row, to keep its section.
  const rows = now.replace(/\n$/, "").split("\n");
  const firstIntrinsic = rows.findIndex((l) => l.split("\t")[2] === "intrinsic");
  const opsAt = firstIntrinsic < 0 ? rows.length : firstIntrinsic;
  const opLines = fresh.filter((l) => l.split("\t")[2] !== "intrinsic");
  const intrLines = fresh.filter((l) => l.split("\t")[2] === "intrinsic");
  const merged = [...rows.slice(0, opsAt), ...opLines, ...rows.slice(opsAt), ...intrLines].join("\n") + "\n";
  const after = parse(merged);
  const moved = new Map<number, number>();
  for (const [key, was] of headOps) {
    const r = after.find((x) => x.key === key);
    if (r && r.op !== was) moved.set(was, r.op);
  }
  for (const l of fresh) console.log(`row: ${l.replaceAll("\t", "  ")}`);
  for (const [a, b] of moved) console.log(`moves: operation ${a} is now ${b}`);
  if (!write) return 0;
  writeFileSync(tablePath, merged);
  if (generate([]) !== 0) return 1;
  let left = 0;
  for (const p of PORTED) {
    const full = join(ROOT, p);
    if (!existsSync(full)) continue;
    const r = resolveOld(readFileSync(full, "utf8"));
    if (r.kept || r.left) console.log(`${p}: ${r.kept} conflict blocks of the old copies resolved to main's, ${r.left} left`);
    left += r.left;
    writeFileSync(full, r.text);
  }
  if (moved.size) {
    const diff = git("diff", "-U0", baseRev, headRev, "--", `${EVAL}/src`, `${EVAL}/specs`, `${EVAL}/proofs`);
    const added = new Map<string, Set<string>>();
    let file = "";
    for (const l of diff.split("\n")) {
      if (l.startsWith("+++ b/")) file = l.slice(6);
      else if (l.startsWith("+") && !l.startsWith("+++")) {
        if (!added.has(file)) added.set(file, new Set());
        added.get(file)!.add(l.slice(1));
      }
    }
    for (const [f, set] of added) {
      const full = join(ROOT, f);
      if (!existsSync(full)) continue;
      const text = readFileSync(full, "utf8").split("\n");
      let changed = false;
      for (let i = 0; i < text.length; i++) {
        if (!set.has(text[i]!)) continue;
        const r = renumber(text[i]!, moved);
        if (r !== text[i]) {
          console.log(`${f}:${i + 1}: ${r.trim()}`);
          text[i] = r;
          changed = true;
        }
      }
      if (changed) writeFileSync(full, text.join("\n"));
    }
  }
  if (left) console.log(`${left} conflict blocks left for a hand: they hold more than the old copies`);
  return left ? 1 : 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
