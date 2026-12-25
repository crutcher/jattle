/**
 * The repository as the TypeScript tools see it (#1208): its tracked files, its crates, and each crate's
 * test modules. `ladder.ts`, `crate_tests.ts` and `limits.ts` take their crates and files from here.
 *
 * **Which files count: the tracked ones.** A file counts when `git ls-files` lists it, in the
 * repository's root; a directory walk is never used, so an untracked scratch file, a build output or a
 * file not yet `git add`ed doesn't count, and every tool agrees on what is there (docs/PITFALLS.md: a new
 * crate exists for the tools only once added). Files are read from the working tree.
 *
 * **What a crate is:** a package with a tracked `BUILD.bazel` that declares a `rattle_library` or a
 * `rattle_binary`, and has a `src/` with tracked files. Its name is the rule's, its deps the packages
 * its `deps = [...]` names (not its own, not test deps), and its files the tracked `.rt` files under its
 * `src/`.
 *
 *     import { crates, tracked } from "../lib/repo.ts";
 */
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { ROOT } from "./toolkit.ts";

/** The tracked files matching git's pathspecs (all of them with none), relative to the root, in git's order. */
export function tracked(...pathspecs: string[]): string[] {
  const out = spawnSync("git", ["ls-files", "-z", "--", ...pathspecs], { cwd: ROOT, encoding: "utf8", maxBuffer: 1 << 30 });
  if (out.status !== 0) throw new Error(`git ls-files failed in ${ROOT}: ${out.stderr}`);
  return out.stdout.split("\0").filter(Boolean);
}

let all: Set<string> | undefined;

/** Whether `path` (relative to the root) is tracked: whether it counts. */
export function isTracked(path: string): boolean {
  all ??= new Set(tracked());
  return all.has(path);
}

/** A tracked file's text, by its path relative to the root. */
export const read = (path: string) => readFileSync(join(ROOT, path), "utf8");

/** A crate: its package, its target's name, the packages it depends on, its BUILD.bazel, and its `src/` files. */
export type Crate = { pkg: string; name: string; deps: string[]; build: string; files: string[] };

/** A package's rattle_library or rattle_binary: its name and the packages it depends on; null if it has none. */
export function parseBuild(pkg: string, text: string): { name: string; deps: string[] } | null {
  const rule = /rattle_(library|binary)\(\s*name\s*=\s*"([^"]+)"/.exec(text);
  if (!rule) return null;
  const deps = new Set<string>();
  const block = /\bdeps\s*=\s*\[([^\]]*)\]/.exec(text.slice(rule.index));
  for (const m of (block?.[1] ?? "").matchAll(/"\/\/([^":]+)(?::[^"]*)?"/g)) {
    if (m[1] !== undefined && m[1] !== pkg) deps.add(m[1]);
  }
  return { name: rule[2] ?? "", deps: [...deps].sort() };
}

/** The crates among tracked `builds` (BUILD.bazel paths), given the tracked `.rt` files and a reader. */
export function crateList(builds: string[], rtFiles: string[], readFile: (path: string) => string): Crate[] {
  const out: Crate[] = [];
  for (const b of builds) {
    const pkg = dirname(b);
    const src = pkg === "." ? "src/" : `${pkg}/src/`;
    const files = rtFiles.filter((f) => f.startsWith(src));
    if (files.length === 0) continue;
    const build = readFile(b);
    const rule = parseBuild(pkg, build);
    if (rule) out.push({ pkg, ...rule, build, files });
  }
  return out;
}

let cache: Crate[] | undefined;

/** Every crate of the repository, in `git ls-files` order of their BUILD.bazel files. */
export function crates(): Crate[] {
  cache ??= crateList(tracked("*BUILD.bazel"), tracked("*.rt"), read);
  return cache;
}

/** The module path of a crate's source file: `src/layout/mod.rt` is `layout`, `src/lib.rt` the root. */
export function modulePath(pkg: string, file: string): string[] {
  return file
    .slice(pkg.length + "/src/".length)
    .replace(/\.rt$/, "")
    .split("/")
    .filter((x) => !["lib", "mod", "main"].includes(x));
}

/** A crate's test modules: each `#[cfg(test)] mod NAME` of its files, as a path (`layout::tests`). */
export function testModules(crate: Pick<Crate, "pkg" | "files">, readFile: (path: string) => string = read): Set<string> {
  const out = new Set<string>();
  for (const f of crate.files) {
    for (const m of readFile(f).matchAll(/#\[cfg\(test\)\]\s*(?:pub )?mod (\w+)/g)) out.add([...modulePath(crate.pkg, f), m[1]].join("::"));
  }
  return out;
}
