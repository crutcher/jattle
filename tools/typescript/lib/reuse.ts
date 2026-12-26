/**
 * Reusing a check's pass on the same inputs (#2253).
 *
 * A check that is a function of its inputs need not run again while they stay the same: a key is the
 * hash of every input, a pass is recorded under its key, and a later run with the same key reports the
 * recorded pass. Only a pass is recorded, so a failure always runs again. The store is shared by every
 * worktree of the clone (`build/reuse` beside the clone's `.git`, or `VERNE_REUSE_DIR`), so one merge
 * lane reuses another's passes.
 *
 * What makes this safe is that the key names EVERY input. A check that reads something its key leaves
 * out would be reused wrongly, so:
 * - a key is built from the bytes the check consumes (the cases sent, the binary run), not from which
 *   sources changed;
 * - where a script may read files beside it, the whole directory is hashed (`tree`);
 * - `PRESUBMIT_FRESH=1` turns reuse off in presubmit, for a run that takes nothing on trust.
 *
 * A record keeps each part's hash, and the last key of each name is kept too, so that a miss can say
 * which parts changed (`changed`).
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readdirSync, readFileSync, realpathSync, renameSync, statSync, writeFileSync } from "node:fs";
import { dirname, isAbsolute, join, resolve } from "node:path";
import { byCodePoint, ROOT } from "./toolkit.ts";

const sha = (bytes: string | Uint8Array) => createHash("sha256").update(bytes).digest("hex");

/** A file's hash, or `absent`. */
export function fileHash(path: string): string {
  const at = isAbsolute(path) ? path : join(ROOT, path);
  return existsSync(at) ? sha(readFileSync(at)) : "absent";
}

/** Every file under `dir` (root-relative or absolute), sorted, as `[path within dir, hash]`. */
export function treeFiles(dir: string): [string, string][] {
  const top = isAbsolute(dir) ? dir : join(ROOT, dir);
  const out: [string, string][] = [];
  const visit = (rel: string) => {
    const at = join(top, rel);
    for (const e of readdirSync(at, { withFileTypes: true })) {
      const next = rel === "" ? e.name : `${rel}/${e.name}`;
      if (e.isDirectory()) visit(next);
      else if (e.isFile()) out.push([next, sha(readFileSync(join(top, next)))]);
    }
  };
  if (statSync(top, { throwIfNoEntry: false })?.isDirectory()) visit("");
  return out.sort((a, b) => byCodePoint(a[0], b[0]));
}

/** A key: named parts, each a hash. Order doesn't matter; a name may be given once. */
export class Key {
  readonly parts = new Map<string, string>();

  /** A part by its text. */
  text(name: string, value: string): this {
    if (this.parts.has(name)) throw new Error(`reuse: the part ${name} is given twice`);
    this.parts.set(name, sha(value));
    return this;
  }

  /** A file's bytes. */
  file(name: string, path: string): this {
    return this.text(name, fileHash(path));
  }

  /** Several files' bytes, with their paths. */
  files(name: string, paths: string[]): this {
    return this.text(name, [...paths].sort(byCodePoint).map((p) => `${p}\0${fileHash(p)}`).join("\n"));
  }

  /** Every file under a directory, with its path. */
  tree(name: string, dir: string): this {
    return this.text(name, treeFiles(dir).map(([p, h]) => `${p}\0${h}`).join("\n"));
  }

  digest(): string {
    return sha([...this.parts].sort((a, b) => byCodePoint(a[0], b[0])).map(([n, h]) => `${n}\0${h}`).join("\n"));
  }
}

/**
 * The TypeScript files `entry` (root-relative) runs: itself and what it imports by a relative path,
 * transitively, sorted. `skip` leaves a file and what only it imports out.
 */
export function tsClosure(entry: string, skip: (path: string) => boolean = () => false): string[] {
  const scanner = new Bun.Transpiler({ loader: "ts" });
  const seen = new Set<string>();
  const visit = (path: string) => {
    if (seen.has(path) || skip(path)) return;
    seen.add(path);
    // A `#!` line is no TypeScript to the scanner.
    for (const imported of scanner.scanImports(readFileSync(join(ROOT, path), "utf8").replace(/^#![^\n]*/, ""))) {
      if (!imported.path.startsWith(".")) continue;
      const next = resolve(join(ROOT, dirname(path)), imported.path).slice(ROOT.length + 1);
      if (existsSync(join(ROOT, next))) visit(next);
    }
  };
  visit(entry);
  return [...seen].sort(byCodePoint);
}

/**
 * The Julia files `entries` (root-relative) may load: themselves and every `NAME.jl` their text names
 * as a string that is a file beside them, transitively, sorted. That is more than they `include` (a name
 * in a comment's string counts), never less, for files that load each other by `@__DIR__`.
 */
export function juliaClosure(entries: string[]): string[] {
  const seen = new Set<string>();
  const visit = (path: string) => {
    if (seen.has(path) || !existsSync(join(ROOT, path))) return;
    seen.add(path);
    for (const m of readFileSync(join(ROOT, path), "utf8").matchAll(/"([\w.\/-]+\.jl)"/g)) visit(join(dirname(path), m[1] ?? ""));
  };
  for (const e of entries) visit(e);
  return [...seen].sort(byCodePoint);
}

/** What says which Julia a command line runs: its words, and the binary's real path, size and time. */
export function juliaIdentity(command: string[]): string {
  const binary = command[0] ?? "";
  const at = existsSync(binary) ? realpathSync(binary) : binary;
  const stat = statSync(at, { throwIfNoEntry: false });
  return [...command, at, String(stat?.size ?? "absent"), String(stat?.mtimeMs ?? "absent")].join("\n");
}

/** A recorded pass. */
export type Pass = { key: string; commit: string; at: string; summary: string; parts: Record<string, string> };

/** The store: `VERNE_REUSE_DIR`, or `build/reuse` beside the clone's `.git`, which every worktree shares. */
export function storeDir(): string {
  if (process.env.VERNE_REUSE_DIR) return process.env.VERNE_REUSE_DIR;
  const done = Bun.spawnSync(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], { cwd: ROOT });
  const common = done.exitCode === 0 ? new TextDecoder().decode(done.stdout).trim() : join(ROOT, ".git");
  return join(dirname(common), "build", "reuse");
}

const safe = (name: string) => name.replace(/[^\w.-]/g, "_");

function readPass(path: string): Pass | null {
  try {
    return JSON.parse(readFileSync(path, "utf8")) as Pass;
  } catch {
    return null;
  }
}

/** The pass recorded for `key` under `name`, if any. */
export function lookup(name: string, key: Key, dir: string = storeDir()): Pass | null {
  const pass = readPass(join(dir, safe(name), `${key.digest()}.json`));
  return pass !== null && pass.key === key.digest() ? pass : null;
}

/** The parts of `key` that differ from the last pass recorded under `name`; null if there is none. */
export function changed(name: string, key: Key, dir: string = storeDir()): string[] | null {
  const last = readPass(join(dir, safe(name), "last.json"));
  if (last === null) return null;
  const names = new Set([...key.parts.keys(), ...Object.keys(last.parts)]);
  return [...names].filter((n) => key.parts.get(n) !== last.parts[n]).sort(byCodePoint);
}

/** Records a pass. Written whole, then renamed, so a reader never sees half a record. */
export function record(name: string, key: Key, commit: string, summary: string, dir: string = storeDir()): void {
  const pass: Pass = { key: key.digest(), commit, at: new Date().toISOString(), summary, parts: Object.fromEntries(key.parts) };
  const folder = join(dir, safe(name));
  mkdirSync(folder, { recursive: true });
  for (const file of [`${pass.key}.json`, "last.json"]) {
    const tmp = join(folder, `.${file}.${process.pid}`);
    writeFileSync(tmp, `${JSON.stringify(pass, null, 1)}\n`);
    renameSync(tmp, join(folder, file));
  }
}

/** The commit checked out, or `unknown`. */
export function headCommit(): string {
  const done = Bun.spawnSync(["git", "rev-parse", "HEAD"], { cwd: ROOT });
  return done.exitCode === 0 ? new TextDecoder().decode(done.stdout).trim() : "unknown";
}
