#!/usr/bin/env bun
/**
 * Every proved crate limits what its functions may do (#950, docs/CRATES.md "Marks"): a
 * `specs/Allows.antt` (Rattle's module limit), listed in `specs/Lib.antt`, whose crate-wide row (`""`)
 * is `no_more`, `heap_aborts`, `fallible_allocations` or `allocations`. A row may be `unrestricted`
 * only for a test module (one its source declares `#[cfg(test)] mod NAME`), or for a host in `HOSTS`,
 * with its reason. Test packages and unproved crates (drivers) are left out.
 *
 *     bun tools/typescript/src/limits.ts
 */
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { crates, isTestPackage } from "./crate_tests.ts";

/** Functions that may do anything, by crate: the hosts at the system's edge (ADR 0002). */
export const HOSTS: Record<string, Record<string, string>> = {
  "crates/rattle/bench": { host: "reads the clock, the arguments and a file, and writes the report" },
  "crates/rattle/bench/tests/host": { "impl-Suite-for-Sleeps::run": "its benchmarks sleep" },
  "crates/rattle/fuzz": { host: "reads the clock, the arguments and files, and writes" },
  "crates/verne/cli": { interpret_deep: "starts a thread for its 1 GiB stack" },
  "crates/verne/cli/verne": { home_tags: "reads the file system and HOME", perform: "writes the output as the program runs" },
  "tests/driver": { read_all: "reads standard input", write_all: "writes to standard output" },
};

const BOUNDED = new Set(["no_more", "heap_aborts", "fallible_allocations", "allocations"]);

export type Row = { path: string; allowance: string };

/** The rows of an `allowances` table. */
export function rows(text: string): Row[] {
  return [...text.matchAll(/\(\s*"([^"]*)"\s*,\s*([a-z_]+)\s*\)/g)].map((m) => ({ path: m[1] ?? "", allowance: m[2] ?? "" }));
}

/** The paths of a crate's test modules: each `#[cfg(test)] mod NAME`, under its file's module path. */
export function testModules(pkg: string): Set<string> {
  const out = new Set<string>();
  const walk = (dir: string) => {
    for (const e of readdirSync(dir)) {
      const f = join(dir, e);
      if (statSync(f).isDirectory()) { walk(f); continue; }
      if (!f.endsWith(".rt")) continue;
      const parts = relative(join(pkg, "src"), f).replace(/\.rt$/, "").split("/").filter((x) => !["lib", "mod", "main"].includes(x));
      for (const m of readFileSync(f, "utf8").matchAll(/#\[cfg\(test\)\]\s*(?:pub )?mod (\w+)/g)) out.add([...parts, m[1]].join("::"));
    }
  };
  if (existsSync(join(pkg, "src"))) walk(join(pkg, "src"));
  return out;
}

/** What is wrong with a crate's table, or none. `tests` are its test modules' paths. */
export function problems(pkg: string, table: string | null, lib: string | null, tests: Set<string> = new Set()): string[] {
  if (table === null) return [`${pkg}: no specs/Allows.antt (docs/CRATES.md, "Marks")`];
  const out: string[] = [];
  if (lib === null || !/^pub mod Allows$/m.test(lib)) out.push(`${pkg}: specs/Lib.antt doesn't list Allows (pub mod Allows)`);
  const rs = rows(table);
  const top = rs.find((r) => r.path === "");
  if (!top) out.push(`${pkg}: no crate-wide row ("")`);
  else if (!BOUNDED.has(top.allowance)) out.push(`${pkg}: the crate-wide row is ${top.allowance}, not a bound`);
  for (const r of rs) {
    if (r.path === "" || r.allowance !== "unrestricted") continue;
    if (!tests.has(r.path) && !(HOSTS[pkg] ?? {})[r.path]) out.push(`${pkg}: ${r.path} is unrestricted, but is no test module and no host in limits.ts's HOSTS`);
  }
  return out;
}

export function main(): number {
  let checked = 0;
  const bad: string[] = [];
  for (const p of crates()) {
    if (isTestPackage(p.pkg) || /proved = False/.test(p.build)) continue;
    checked++;
    const t = join(p.pkg, "specs", "Allows.antt"), l = join(p.pkg, "specs", "Lib.antt");
    bad.push(...problems(p.pkg, existsSync(t) ? readFileSync(t, "utf8") : null, existsSync(l) ? readFileSync(l, "utf8") : null, testModules(p.pkg)));
  }
  for (const b of bad) console.log(b);
  if (bad.length === 0) console.log(`${checked} proved crates limit what their functions may do`);
  return bad.length === 0 ? 0 : 1;
}

if (import.meta.main) process.exit(main());
