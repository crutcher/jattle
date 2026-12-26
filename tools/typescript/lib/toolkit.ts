/**
 * Shared plumbing for the TypeScript tools (#829; from `tools/python/toolkit.py`, which stays until its
 * last Python importer is ported): the repository's root and the reference Julia, so far. Each tool
 * imports what it needs.
 */
import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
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

/** The Julia binary to try first: `JULIA` in the environment, or `julia` on the path. */
export const JULIA = process.env.JULIA ?? "julia";

/** The Julia version Verne follows (`tools/reference_julia`). */
export function referenceJulia(): string {
  return readFileSync(join(ROOT, "tools", "reference_julia"), "utf8").trim();
}

/**
 * The reference profile's command line after `julia` (`tools/reference_julia_flags`: `-O1
 * --startup-file=no`, ADR 0008). Every run of the reference Julia takes it; a version check may not.
 */
export function referenceFlags(): string[] {
  return readFileSync(join(ROOT, "tools", "reference_julia_flags"), "utf8").trim().split(/\s+/);
}

let found: string | null = null;

/**
 * The Julia binary the tools run. `JULIA` if it is the reference, or names something else on purpose
 * (`JULIA=…` in the environment is never overridden); else what the one finder,
 * `tools/shell/julia_probe.sh --bindir`, finds: `julia` through juliaup's launcher or in juliaup's own
 * directories, for a shell whose PATH has no reference `julia` (#1772). Asked once a process.
 */
export function findJulia(): string {
  if (found === null) {
    found = JULIA;
    if (process.env.JULIA === undefined && juliaVersion(JULIA) !== referenceJulia()) {
      const out = spawnSync(join(ROOT, "tools", "shell", "julia_probe.sh"), ["--bindir"], { encoding: "utf8", timeout: 300_000 });
      if (out.error === undefined && out.status === 0 && out.stdout.trim() !== "") found = join(out.stdout.trim(), "julia");
    }
  }
  return found;
}

/** The command that runs the reference Julia on `args`, with the profile's flags first. */
export function juliaCommand(...args: string[]): string[] {
  return [findJulia(), ...referenceFlags(), ...args];
}

/**
 * The version of the Julia that would run in the repository's root, or null if there is none. Asked in
 * the root, where the tools run Julia: juliaup's directory overrides make `julia` another version
 * elsewhere (Python's `julia_version` asks in the working directory).
 */
export function juliaVersion(julia: string = findJulia()): string | null {
  const out = spawnSync(julia, ["--startup-file=no", "-e", "print(VERSION)"], { cwd: ROOT, encoding: "utf8", timeout: 120_000 });
  return out.error === undefined && out.status === 0 ? out.stdout.trim() : null;
}

/**
 * Why a tool that compares with Julia can't run, or null if the Julia that would run is the reference
 * one: the message Python's `require_reference_julia` stops with.
 */
export function referenceJuliaProblem(julia: string = findJulia()): string | null {
  const have = juliaVersion(julia);
  const want = referenceJulia();
  if (have === want) return null;
  return (
    `error: this needs Julia ${want} (tools/reference_julia), and \`${julia}\` ` +
    (have ? `is ${have}` : "doesn't run") +
    ": tools/shell/julia_probe.sh --bindir says where it looked; or set JULIA"
  );
}

/** A tool's way out, as Python's `sys.exit(message)`: its `main` prints the message to stderr and returns the status. */
export class Exit extends Error {
  constructor(
    message: string,
    readonly status = 1,
  ) {
    super(message);
  }
}

/** An Exit unless the Julia that would run is the reference one (Python's `require_reference_julia`). */
export function requireReferenceJulia(): void {
  const problem = referenceJuliaProblem();
  if (problem !== null) throw new Exit(problem);
}

/** Whether the Julia that would run is the reference one. */
export function haveReferenceJulia(julia: string = findJulia()): boolean {
  return juliaVersion(julia) === referenceJulia();
}

/** The number of lines Python's `str.splitlines()` gives. */
export const lineCount = (text: string) => splitLines(text).length;

/** Python's `\w`, which knows Unicode letters and digits; JavaScript's knows only ASCII. Use with `u`. */
export const WORD = String.raw`[\p{L}\p{N}_]`;

/** Python's whitespace, as `str.isspace` and `\s` know it: JavaScript's `\s` also counts U+FEFF, and
 * leaves out U+001C to U+001F and U+0085. */
export const SPACE = String.raw`[\t\n\v\f\r\x1c-\x20\x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]`;
const LEADING = new RegExp(`^${SPACE}+`, "u");
const TRAILING = new RegExp(`${SPACE}+$`, "u");

/** Python's `str.strip()`. */
export const pyStrip = (s: string) => s.replace(LEADING, "").replace(TRAILING, "");

/** Python's `str.splitlines()`. */
export function splitLines(text: string): string[] {
  if (text === "") return [];
  const parts = text.split(/\r\n|[\n\r\v\f\x1c\x1d\x1e\x85\u2028\u2029]/u);
  if (parts.at(-1) === "") parts.pop();
  return parts;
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

/** Whether `path` is a directory (following links); false if it doesn't exist. */
export const isDir = (path: string) => statSync(path, { throwIfNoEntry: false })?.isDirectory() ?? false;

/** Every file under `dir` whose name ends in `suffix`, at any depth, sorted as Python sorts paths (part by part). */
export function walk(dir: string, suffix: string | string[]): string[] {
  const suffixes = typeof suffix === "string" ? [suffix] : suffix;
  const out: string[] = [];
  const visit = (d: string) => {
    let entries;
    try {
      entries = readdirSync(d, { withFileTypes: true });
    } catch {
      return;
    }
    for (const e of entries) {
      const p = join(d, e.name);
      if (e.isDirectory()) visit(p);
      else if (suffixes.some((x) => e.name.endsWith(x)) && (e.isFile() || (e.isSymbolicLink() && statSync(p, { throwIfNoEntry: false })?.isFile()))) out.push(p);
    }
  };
  visit(dir);
  return out.sort(comparePaths);
}

/** Python's `re.escape`, as far as a JavaScript pattern in `u` mode (which refuses needless escapes) needs. */
export const reEscape = (s: string) => s.replace(/[.*+?^${}()|[\]\\/]/g, "\\$&");

/** Python's `^` and `$` under `re.M`: at a `\n` only (JavaScript's `m` also takes `\r`, U+2028 and U+2029). */
export const BOL = "(?:^|(?<=\\n))";
export const EOL = "(?=\\n|$)";

/**
 * The variants of `pub enum NAME { … }` in a Rattle source file, in order, each with its payload's
 * parenthesized type (`"(u32)"`) or `""` (`toolkit.py`'s `rattle_enum`, which stays for its Python
 * importers).
 */
export function rattleEnum(path: string, name: string): [string, string][] {
  const text = readFileSync(path, "utf8").replace(/\r\n?/g, "\n");
  const m = new RegExp(`pub enum ${reEscape(name)} \\{(.*?)${BOL}\\}`, "su").exec(text);
  if (!m) throw new Error(`no \`pub enum ${name}\` in ${path}`);
  const variant = new RegExp(`${BOL}${SPACE}*(${WORD}+)(\\(${WORD}+\\))?,`, "gu");
  return [...(m[1] ?? "").matchAll(variant)].map((v) => [v[1] ?? "", v[2] ?? ""]);
}

/** The names of `pub enum NAME`'s variants, in order. */
export const rattleVariants = (path: string, name: string) => rattleEnum(path, name).map(([v]) => v);

/** Python's code-point order on strings (JavaScript's `<` compares UTF-16 units). */
export function byCodePoint(a: string, b: string): number {
  const x = [...a];
  const y = [...b];
  for (let i = 0; i < Math.min(x.length, y.length); i++) {
    const d = (x[i]?.codePointAt(0) ?? 0) - (y[i]?.codePointAt(0) ?? 0);
    if (d) return d;
  }
  return x.length - y.length;
}

/**
 * Python's `sorted(glob.glob(DIR + "/**" + "/*" + SUFFIX, recursive=True))`: the files under DIR whose
 * names end in SUFFIX, hidden files and folders left out, symbolic links to folders followed.
 */
export function pyGlob(dir: string, suffix: string): string[] {
  const out: string[] = [];
  const walk = (d: string) => {
    for (const e of readdirSync(d, { withFileTypes: true })) {
      if (e.name.startsWith(".")) continue;
      const path = `${d}/${e.name}`;
      if (e.isDirectory() || (e.isSymbolicLink() && isDir(path))) walk(path);
      else if (e.name.endsWith(suffix)) out.push(path);
    }
  };
  if (isDir(dir)) walk(dir);
  return out.sort(byCodePoint);
}
