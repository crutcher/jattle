/**
 * Shared plumbing for the TypeScript tools (#829; from `tools/python/toolkit.py`, which stays until its
 * last Python importer is ported): the repository's root so far. Each tool imports what it needs.
 */
import { existsSync } from "node:fs";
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
