#!/usr/bin/env bun
/**
 * No tracked text names one of `expect`'s checks without its qualifier (#980, ADR 0005; ported from
 * `tools/python/check_names.py`, #829).
 *
 * The checks are named for their environment: `verify_that_pure!`, `verify_that_why!`, `expect_that_pure!`,
 * `expect_that_io!`, `assert_that_panics!`, `verify_true_pure!`, `expect_true_pure!`, `expect_true_io!`, the `_fails_`
 * family, and `prove_that!`/`prove_true!`/`prove_fails!` (the full list is `checks.ts`, held to `expect`'s exports). A bare `verify_that!`, `expect_that!`, `assert_that!`, `verify_true!` or
 * `expect_true!` is a name from before the qualifiers, as is `check`'s `check_all!` (now `check_all_pure!` and
 * `check_all_io!`). A line that names googletest is exempt: googletest-rust's
 * own macros have the bare names. `adr/` keeps its words.
 *
 *     bun tools/typescript/src/check_names.ts
 */
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { BARE_NAMES } from "./checks.ts";

const BARE = new RegExp(`(?<![\\p{L}\\p{N}_$:])(${BARE_NAMES.join("|")})!`, "gu");

/** Each `path:line: name!` that names a check without its qualifier. */
export function problems(path: string, text: string): string[] {
  const found: string[] = [];
  text.split("\n").forEach((line, i) => {
    if (line.includes("googletest")) return;
    for (const m of line.matchAll(BARE)) found.push(`${path}:${i + 1}: ${m[0]}`);
  });
  return found;
}

export function main(): number {
  const files = spawnSync("git", ["ls-files", "*.md", "*.rt"], { encoding: "utf8" }).stdout.split("\n").filter(Boolean);
  const found = files.filter((f) => !f.startsWith("adr/")).flatMap((f) => problems(f, readFileSync(f, "utf8")));
  for (const p of found) console.log(p);
  if (found.length > 0) console.error(`${found.length} check(s) named without a qualifier: see the expect crate's README`);
  return found.length > 0 ? 1 : 0;
}

if (import.meta.main) process.exit(main());
