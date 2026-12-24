#!/usr/bin/env bun
/**
 * Every path an ADR names under `tools/`, `crates/`, `bazel/` or `tests/` exists (the maintainer, #980): a
 * decision is distinct from the machinery that enforces it, so when a tool or a crate moves or is ported,
 * the ADR's reference is kept current. This makes a stale reference a presubmit failure.
 *
 *     bun tools/typescript/src/adr_refs.ts
 */
import { existsSync, readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";

const PATH = /`((?:tools|crates|bazel|tests)\/[^`\s]+?)`/g;

/** Each `path:line: ref` whose ref names no file or directory, given what exists. */
export function stale(path: string, text: string, exists: (p: string) => boolean): string[] {
  const out: string[] = [];
  text.split("\n").forEach((line, i) => {
    for (const m of line.matchAll(PATH)) {
      const ref = (m[1] ?? "").replace(/[),.:;]+$/, "");
      if (/[*{}<>]|\bNAME\b|\bGROUP\b|\.\.\./.test(ref)) continue; // a pattern, not a path
      if (!exists(ref)) out.push(`${path}:${i + 1}: ${ref}`);
    }
  });
  return out;
}

export function main(): number {
  const files = spawnSync("git", ["ls-files", "adr/*.md"], { encoding: "utf8" }).stdout.split("\n").filter(Boolean);
  const found = files.flatMap((f) => stale(f, readFileSync(f, "utf8"), existsSync));
  for (const p of found) console.log(p);
  if (found.length > 0) console.error(`${found.length} ADR reference(s) to machinery that isn't there: keep them current (adr/README.md)`);
  return found.length > 0 ? 1 : 0;
}

if (import.meta.main) process.exit(main());
