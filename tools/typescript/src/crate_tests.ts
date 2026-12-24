#!/usr/bin/env bun
/**
 * Every crate has tests (#1189, docs/CRATES.md "Tests"). A crate (a package with a `rattle_library` or
 * `rattle_binary` and a `src/`) has tests when one of these holds:
 *
 * - it is a test package itself: named `tests` or `laws`, or under `tests/conformance`;
 * - it has its own: a `rattle_test` target, and a `#[test]` in its `src/`;
 * - a package is dedicated to them: `NAME/tests`, `NAME/laws`, or one named in `HOMES`;
 * - it has no code (no `fn` in its `src/`): a crate of lemmas, checked by its proofs.
 *
 * A crate without tests yet is listed in `PENDING`, with the issue that adds them; a listed crate that
 * has tests is reported too, so the list only shrinks.
 *
 *     bun tools/typescript/src/crate_tests.ts
 */
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { join } from "node:path";

/** Crates whose tests live in a package of another name. */
export const HOMES: Record<string, string> = {
  "crates/verne/syntax": "crates/verne/syntax/matchers", // the parser's unit tests (and the lexer's)
};

/** Crates without tests yet (#1189). */
export const PENDING: string[] = [
  "crates/math/bigfloat",
  "crates/util/numtext",
  "crates/rattle/corpus",
  "crates/math/nat/testing",
  "crates/verne/lower/testing",
  "crates/verne/ast/driver",
  "crates/verne/base/driver",
  "crates/verne/cli/driver",
  "crates/verne/cli/verne",
  "crates/verne/eval/driver",
  "crates/verne/lower/driver",
  "crates/verne/syntax/driver",
  "crates/verne/types/driver",
  "tests/driver",
  "tests/driver/outcome",
  "tests/drivers/bigfloat",
  "tests/drivers/bigint",
  "tests/drivers/nat",
];

export type Pkg = { pkg: string; build: string; src: string };

/** Whether `pkg` is a test package itself. */
export function isTestPackage(pkg: string): boolean {
  return /(^|\/)(tests|laws)$/.test(pkg) || pkg.startsWith("tests/conformance/");
}

/** Whether a crate has its own tests: a `rattle_test` target, and a `#[test]` in its source. */
export function hasOwnTests(build: string, src: string): boolean {
  return build.includes("rattle_test(") && src.includes("#[test]");
}

/** Why `pkg` has tests, or null. `pkgs` is every crate's path. */
export function testedBy(p: Pkg, pkgs: Set<string>): string | null {
  if (isTestPackage(p.pkg)) return "a test package";
  if (!/\bfn\s+\w+/.test(p.src)) return "no code: lemmas only";
  if (hasOwnTests(p.build, p.src)) return "its own";
  for (const home of [`${p.pkg}/tests`, `${p.pkg}/laws`, HOMES[p.pkg]]) if (home && pkgs.has(home)) return home;
  return null;
}

function sources(dir: string): string {
  let out = "";
  for (const e of readdirSync(dir)) {
    const f = join(dir, e);
    if (statSync(f).isDirectory()) out += sources(f);
    else if (f.endsWith(".rt")) out += readFileSync(f, "utf8");
  }
  return out;
}

export function crates(): Pkg[] {
  const builds = spawnSync("git", ["ls-files", "*BUILD.bazel"], { encoding: "utf8" }).stdout.split("\n").filter(Boolean);
  const out: Pkg[] = [];
  for (const b of builds) {
    const pkg = b.replace(/\/?BUILD\.bazel$/, "");
    const build = readFileSync(b, "utf8");
    if (!/rattle_(library|binary)\(/.test(build) || !existsSync(join(pkg, "src"))) continue;
    out.push({ pkg, build, src: sources(join(pkg, "src")) });
  }
  return out;
}

export function main(): number {
  const all = crates();
  const pkgs = new Set(all.map((p) => p.pkg));
  let bad = 0;
  for (const p of all) {
    const why = testedBy(p, pkgs);
    const pending = PENDING.includes(p.pkg);
    if (why === null && !pending) {
      console.log(`${p.pkg}: no tests (its own #[test]s, or NAME/tests or NAME/laws): docs/CRATES.md, "Tests"`);
      bad++;
    } else if (why !== null && pending) {
      console.log(`${p.pkg}: has tests (${why}); take it off crate_tests.ts's PENDING`);
      bad++;
    }
  }
  for (const p of PENDING) if (!pkgs.has(p)) { console.log(`${p}: in PENDING, but no such crate`); bad++; }
  if (bad === 0) console.log(`${all.length - PENDING.length} of ${all.length} crates have tests; ${PENDING.length} pending (#1189)`);
  return bad === 0 ? 0 : 1;
}

if (import.meta.main) process.exit(main());
