#!/usr/bin/env bun
/**
 * The size of each Rattle crate, and the time an edit to it takes to reprove (#143; ported from
 * `tools/python/crate_size.py`, #829).
 *
 * A build reproves the whole of an edited crate, so a large crate makes every edit slow. AGENTS.md's
 * rule: split a crate when an edit's reproof passes about 30 seconds. Lines are the cheap proxy for
 * that, and presubmit warns past the budget here.
 *
 *     bun tools/typescript/src/crate_size.ts                 lines per crate, largest first; warns past the budget
 *     bun tools/typescript/src/crate_size.ts --check         the same, and exits 1 if a crate is past the budget
 *     bun tools/typescript/src/crate_size.ts --time nat      also times a reproof: an edit to nat's root file, then a build
 *     bun tools/typescript/src/crate_size.ts --budget N      another line budget (default 10000)
 *
 * Lines are those of a crate's `src/` (`.rt`), `specs/`, `proofs/` and `lemmas/` (`.antt`).
 * `--time CRATE...` (by name, or by package where names repeat) adds a comment line to the crate's root
 * file, builds the crate, and restores the file. Bazel reruns the crate's whole theorem check (one step),
 * though not its dependencies', so this is the time of any edit to it: a comment, a function body and a
 * spec cost about the same.
 */
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import { BUDGET, crates, lines, type Crate } from "../lib/crate_size.ts";
import { comparePaths, ROOT } from "../lib/toolkit.ts";

export type Sized = Crate & { lines: number };

/** The crates, largest first; then by package and target, last first, as Python's `sorted(reverse=True)`. */
export function bySize(all: Sized[]): Sized[] {
  return [...all].sort(
    (a, b) => b.lines - a.lines || comparePaths(b.pkg, a.pkg) || (a.target < b.target ? 1 : a.target > b.target ? -1 : 0),
  );
}

/** A crate's row: its lines, its target and its package, marked when past `budget`. */
export function row(c: Sized, budget: number): string {
  const mark = c.lines > budget ? "  over the budget" : "";
  return `${String(c.lines).padStart(7)}  ${c.target.padEnd(20)} ${c.pkg}${mark}`;
}

class Stop extends Error {}

function rootFile(pkg: string): string {
  for (const name of ["lib.rt", "main.rt"]) {
    const path = join(ROOT, pkg, "src", name);
    if (existsSync(path)) return path;
  }
  throw new Stop(`error: ${pkg} has no src/lib.rt or src/main.rt`);
}

/** The time to rebuild `target` after an edit to its root file, which is then restored. */
function reproofSeconds(pkg: string, target: string): number {
  const path = rootFile(pkg);
  const original = readFileSync(path);
  const label = `//${pkg}:${target}`;
  // Built first, so that only the edit is timed.
  const first = spawnSync("bazel", ["build", label], { cwd: ROOT, encoding: "utf8" });
  if (first.status !== 0) throw new Stop(`error: ${label} didn't build:\n${(first.stderr ?? "").slice(-2000)}`);
  let done;
  let seconds;
  try {
    writeFileSync(path, Buffer.concat([original, Buffer.from(`// crate_size.ts timing edit ${Date.now() / 1000}\n`)]));
    const start = performance.now();
    done = spawnSync("bazel", ["build", label], { cwd: ROOT, encoding: "utf8" });
    seconds = (performance.now() - start) / 1000;
  } finally {
    writeFileSync(path, original);
  }
  if (done.status !== 0) throw new Stop(`error: ${label} didn't build:\n${(done.stderr ?? "").slice(-2000)}`);
  return seconds;
}

const USAGE = "usage: crate_size.ts [--check] [--time CRATE [CRATE ...]] [--budget BUDGET]";

export function main(argv: string[]): number {
  let check = false;
  let budget = BUDGET;
  const time: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (a === "-h" || a === "--help") {
      console.log(USAGE);
      return 0;
    } else if (a === "--check") check = true;
    else if (a === "--budget" || a.startsWith("--budget=")) {
      const v = a.includes("=") ? a.slice(a.indexOf("=") + 1) : argv[++i];
      if (v === undefined || !/^\s*[+-]?\d+\s*$/.test(v)) return usage("--budget needs an integer");
      budget = Number(v);
    } else if (a === "--time") {
      const start = time.length;
      while (i + 1 < argv.length && !(argv[i + 1] ?? "").startsWith("-")) time.push(argv[++i] ?? "");
      if (time.length === start) return usage("--time needs at least one CRATE");
    } else return usage(`unrecognized arguments: ${a}`);
  }

  const sizes = bySize(crates().map((c) => ({ ...c, lines: lines(c.pkg) })));
  for (const c of sizes) console.log(row(c, budget));
  const byName = new Map<string, Sized[]>();
  for (const c of sizes) {
    byName.set(c.target, [...(byName.get(c.target) ?? []), c]);
    byName.set(c.pkg, [c]);
  }
  try {
    for (const name of time) {
      const matches = byName.get(name.replace(/\/+$/, "")) ?? [];
      const only = matches[0];
      if (matches.length !== 1 || only === undefined) throw new Stop(`error: ${name} names ${matches.length} crates: give its package's path`);
      console.log(`${only.pkg}: an edit reproves in ${reproofSeconds(only.pkg, only.target).toFixed(0)} s`);
    }
  } catch (e) {
    if (e instanceof Stop) {
      console.error(e.message);
      return 1;
    }
    throw e;
  }
  const over = sizes.filter((c) => c.lines > budget);
  for (const c of over) {
    console.error(`warning: ${c.target} (${c.pkg}) has ${c.lines} lines, past the budget of ${budget}: split it (AGENTS.md, #143)`);
  }
  return check && over.length > 0 ? 1 : 0;
}

function usage(message: string): number {
  console.error(`${USAGE}\ncrate_size.ts: error: ${message}`);
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
