/**
 * Shared plumbing for the TypeScript tools (#829; from `tools/python/toolkit.py`, which stays until its
 * last Python importer is ported): the repository's root and the reference Julia, so far. Each tool
 * imports what it needs.
 */
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";

/**
 * The repository's root, wherever a tool is run from: the nearest directory above this file with a
 * `MODULE.bazel`, never a count of levels (docs/PITFALLS.md: a path's depth broke when a crate moved).
 */
export const ROOT = findRoot(import.meta.dir);

export function findRoot(from: string): string {
  for (let dir = from; ; dir = dirname(dir)) {
    if (existsSync(join(dir, "MODULE.bazel"))) return dir;
    if (dirname(dir) === dir) throw new Error(`no MODULE.bazel above ${from}`);
  }
}

/** The Julia binary to run: `JULIA` in the environment, or `julia` on the path. */
export const JULIA = process.env.JULIA ?? "julia";

/** The Julia version Verne follows (`tools/reference_julia`). */
export function referenceJulia(): string {
  return readFileSync(join(ROOT, "tools", "reference_julia"), "utf8").trim();
}

/**
 * The version of the Julia that would run in the repository's root, or null if there is none. Asked in
 * the root, where the tools run Julia: juliaup's directory overrides make `julia` another version
 * elsewhere (Python's `julia_version` asks in the working directory).
 */
export function juliaVersion(julia: string = JULIA): string | null {
  const out = spawnSync(julia, ["--startup-file=no", "-e", "print(VERSION)"], { cwd: ROOT, encoding: "utf8", timeout: 120_000 });
  return out.error === undefined && out.status === 0 ? out.stdout.trim() : null;
}

/** Whether the Julia that would run is the reference one. */
export function haveReferenceJulia(julia: string = JULIA): boolean {
  return juliaVersion(julia) === referenceJulia();
}

/**
 * The number of lines Python's `str.splitlines()` gives: besides `\n`, `\r\n` and `\r`, it ends a line
 * at `\v`, `\f`, U+001C to U+001E, U+0085, U+2028 and U+2029.
 */
export function lineCount(text: string): number {
  if (text === "") return 0;
  const parts = text.split(/\r\n|[\n\r\v\f\x1c\x1d\x1e\x85\u2028\u2029]/u);
  return parts.at(-1) === "" ? parts.length - 1 : parts.length;
}

/** Python's ordering of two `PurePosixPath`s: part by part, so `a/x` comes before `a-b/x`. */
export function comparePaths(a: string, b: string): number {
  const pa = a.split("/");
  const pb = b.split("/");
  for (let i = 0; i < Math.min(pa.length, pb.length); i++) {
    const x = pa[i] ?? "";
    const y = pb[i] ?? "";
    if (x !== y) return x < y ? -1 : 1;
  }
  return pa.length - pb.length;
}
