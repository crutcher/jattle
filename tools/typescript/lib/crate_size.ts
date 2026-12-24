/**
 * The Rattle crates and their sizes (#143; ported from `tools/python/crate_size.py`, #829): the library
 * half of `src/crate_size.ts`, shared with `crate_dirs.ts`. `tools/python/crate_size.py` keeps a copy of
 * `crates` and `lines` until its last Python importer is ported.
 */
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { lineCount, ROOT } from "./toolkit.ts";

/**
 * Lines of code, specs and proofs past which presubmit warns. Measured when this was set (2026-12-20),
 * an edit reproved in 49 s for syntax (21,000 lines), 5 s for nat (3,600) and 9 s for bigfloat (1,300,
 * with harder proofs): a crate reaches 30 s somewhere past 10,000.
 */
export const BUDGET = 10000;

/** What a reproof reads: each part of a crate, and its files' suffix. */
export const PARTS: Record<string, string> = { src: ".rt", specs: ".antt", proofs: ".antt", lemmas: ".antt" };

/** A package with a rattle_library or rattle_binary, relative to the root, and its target's name. */
export type Crate = { pkg: string; target: string };

/** Each package with a rattle_library or rattle_binary and a `src/`, in `git ls-files` order. */
export function crates(): Crate[] {
  const tracked = spawnSync("git", ["ls-files", "*BUILD.bazel"], { cwd: ROOT, encoding: "utf8" }).stdout;
  const found: Crate[] = [];
  for (const build of tracked.split(/\s+/).filter(Boolean)) {
    const pkg = dirname(build);
    if (!isDir(join(ROOT, pkg, "src"))) continue;
    const rule = /rattle_(library|binary)\(\s*name\s*=\s*"([^"]+)"/.exec(readFileSync(join(ROOT, build), "utf8"));
    if (rule) found.push({ pkg, target: rule[2] ?? "" });
  }
  return found;
}

function isDir(path: string): boolean {
  return existsSync(path) && statSync(path).isDirectory();
}

/** The files under `dir` whose names end in `suffix`, at any depth. */
function filesUnder(dir: string, suffix: string): string[] {
  if (!isDir(dir)) return [];
  return readdirSync(dir, { recursive: true, encoding: "utf8" })
    .map((p) => join(dir, p))
    .filter((p) => p.endsWith(suffix) && statSync(p).isFile());
}

/** The lines of a crate's code, specs, proofs and lemmas: what an edit's reproof reads. */
export function lines(pkg: string): number {
  let total = 0;
  for (const [part, suffix] of Object.entries(PARTS)) {
    for (const path of filesUnder(join(ROOT, pkg, part), suffix)) total += lineCount(readFileSync(path, "utf8"));
  }
  return total;
}
