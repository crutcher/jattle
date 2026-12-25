#!/usr/bin/env bun
/**
 * Applies the mechanical fixes a crate's `.dev` output names, and runs `.dev` again until none is left
 * (ported from `tools/python/fix_dev.py`, #829).
 *
 * - **Imports** (spill 002, 115 build cycles): AnTT's "not in scope" errors name the line to add, "add
 *   `from std.Bool use false`". The name goes into a one-line `from M use ...` already in the file's
 *   header, or a new `from M use name` line goes after the header's last import.
 * - **Declaration order** (spill 031, about 30 build cycles): "the file declares it further down, at line
 *   N" means a name is used above its definition. The definition's block (its comments, signature and
 *   clauses, to the next blank line) moves above the top-level block that uses it. A definition inside a
 *   `mutual` block or a record is left alone, as is one that would move twice.
 *
 *     bun tools/typescript/src/fix_dev.ts //crates/verne/eval:eval [--only PREFIX] [--dry-run]
 *     bun tools/typescript/src/fix_dev.ts --from OUTPUT.txt [--dry-run]     # a saved .dev output, applied once
 *
 * It prints each fix, and exits 0. Errors of other kinds are left for you.
 */
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { isAbsolute, join } from "node:path";
import { ANSI, run } from "../lib/devout.ts";
import { pyStrip, ROOT, SPACE, splitLines } from "../lib/toolkit.ts";

/** Python's `[^…\s]`: SPACE's characters, and `extra`, negated. */
const notSpace = (extra = "") => `[^${extra}${SPACE.slice(1, -1)}]`;

const LATER = /`([^`]+)` is not in scope: the file declares it further down, at line (\d+)/u;
const USE = new RegExp(`^${SPACE}*-->${SPACE}*(${notSpace(":")}+\\.antt):(\\d+):\\d+`, "u");
const WHERE = new RegExp(`^${SPACE}*-->${SPACE}*(${notSpace(":")}+\\.antt):\\d+:\\d+`, "u");
const IMPORT = new RegExp(`^(from ${notSpace()}+ use|use ${notSpace()}+)`, "u");

const ADD = new RegExp(`add \`from (${notSpace("`")}+) use (${notSpace("`,")}+)\``, "u");

export type Wanted = [file: string, module: string, name: string];
export type Misordered = [file: string, name: string, declared: number, used: number];

/** The lines of a `.dev` output, without colour, as Python's `splitlines` gives them. */
const devLines = (text: string) => splitLines(text.replace(ANSI, ""));

/** The (file, module, name) triples the errors in a `.dev` output ask for, in order, once each. */
export function wanted(text: string): Wanted[] {
  const out: Wanted[] = [];
  let pending: [string, string] | null = null;
  for (const line of devLines(text)) {
    if (line.startsWith("error:")) {
      const m = ADD.exec(line);
      pending = m ? [m[1] ?? "", m[2] ?? ""] : null;
      continue;
    }
    const w = WHERE.exec(line);
    if (w && pending) {
      const item: Wanted = [w[1] ?? "", pending[0], pending[1]];
      if (!out.some((o) => o[0] === item[0] && o[1] === item[1] && o[2] === item[2])) out.push(item);
      pending = null;
    }
  }
  return out;
}

/** Python's `str.rstrip()`. */
const rstrip = (s: string) => s.replace(new RegExp(`${SPACE}+$`, "u"), "");

const indented = (line: string | undefined) => line !== undefined && (line.startsWith(" ") || line.startsWith("\t"));

/**
 * The index after the header's last import line (and its indented continuation lines), or after a
 * `mod … where` line, or 0.
 */
export function headerEnd(lines: string[]): number {
  let last: number | null = null;
  let i = 0;
  while (i < lines.length) {
    const line = lines[i] ?? "";
    if (IMPORT.test(line)) {
      let j = i + 1;
      while (j < lines.length && indented(lines[j]) && pyStrip(lines[j] ?? "")) j += 1;
      last = j;
      i = j;
      continue;
    }
    if (line.startsWith("mod ") && rstrip(line).endsWith("where")) last = i + 1;
    else if (pyStrip(line) && !line.startsWith("--") && !line.startsWith("mod ")) break;
    i += 1;
  }
  return last ?? 0;
}

/** Python's `len`, in code points. */
const len = (s: string) => [...s].length;

/** `lines` with `name` imported from `module`; unchanged (the same array) if it already is. */
export function addImport(lines: string[], module: string, name: string): string[] {
  const prefix = `from ${module} use `;
  const end = headerEnd(lines);
  for (let k = 0; k < end; k++) {
    const line = lines[k] ?? "";
    if (!line.startsWith(prefix)) continue;
    const continued = k + 1 < lines.length && indented(lines[k + 1]) && pyStrip(lines[k + 1] ?? "") !== "";
    const names = line.slice(prefix.length).split(",").map(pyStrip);
    if (names.includes(name)) return lines;
    if (!continued && len(line) + len(name) + 2 <= 120) return [...lines.slice(0, k), rstrip(line) + ", " + name, ...lines.slice(k + 1)];
  }
  return [...lines.slice(0, end), prefix + name, ...lines.slice(end)];
}

/** The (file, name, declared line, used line) of each declaration-order error, once each. */
export function misordered(text: string): Misordered[] {
  const out: Misordered[] = [];
  let pending: [string, number] | null = null;
  for (const line of devLines(text)) {
    if (line.startsWith("error:")) {
      const m = LATER.exec(line);
      pending = m ? [m[1] ?? "", Number(m[2])] : null;
      continue;
    }
    const w = USE.exec(line);
    if (w && pending) {
      const item: Misordered = [w[1] ?? "", pending[0], pending[1], Number(w[2])];
      if (!out.some((o) => o[0] === item[0] && o[1] === item[1])) out.push(item);
      pending = null;
    }
  }
  return out;
}

/**
 * The [start, end) of the paragraph holding line index `k`: a top-level definition's comments,
 * signature and clauses run without a blank line, and blank lines part definitions.
 */
export function topBlock(lines: string[], k: number): [number, number] {
  let start = k;
  while (start > 0 && pyStrip(lines[start - 1] ?? "")) start -= 1;
  let end = k;
  while (end < lines.length && pyStrip(lines[end] ?? "")) end += 1;
  return [start, end];
}

/**
 * `lines` with the definition at line `declared` (from 1) moved above the top-level block that holds
 * line `used`; unchanged (the same array) if the definition is indented (in a `mutual` block or a
 * record), or is already above.
 */
export function moveUp(lines: string[], declared: number, used: number): string[] {
  const d = declared - 1;
  const u = used - 1;
  const at = lines[d];
  if (!(d >= 0 && d < lines.length) || !(u >= 0 && u < lines.length) || !at || at[0] === " " || at[0] === "\t") return lines;
  const [ds, de] = topBlock(lines, d);
  const [us] = topBlock(lines, u);
  if (ds <= us) return lines;
  const block = lines.slice(ds, de);
  const rest = [...lines.slice(0, ds), ...lines.slice(de < lines.length && !pyStrip(lines[de] ?? "") ? de + 1 : de)];
  return [...rest.slice(0, us), ...block, "", ...rest.slice(us)];
}

const same = (a: string[], b: string[]) => a.length === b.length && a.every((x, i) => x === b[i]);

/** A file's lines, split at `\n` after Python's universal newlines turn `\r\n` and `\r` into `\n`. */
const readLines = (path: string) => readFileSync(path, "utf8").replace(/\r\n?/g, "\n").split("\n");

/** Moves each misordered definition up; gives the moves made, as `file: name above line N`. */
export function applyOrder(items: Misordered[], dryRun = false, root: string = ROOT): string[] {
  const done: string[] = [];
  for (const [path, name, declared, used] of items) {
    const full = isAbsolute(path) ? path : join(root, path);
    if (!existsSync(full)) continue;
    const lines = readLines(full);
    const next = moveUp(lines, declared, used);
    if (!same(next, lines)) {
      done.push(`${path}: ${name} moved above line ${used}`);
      if (!dryRun) writeFileSync(full, next.join("\n"));
      break; // one move a round: the lines the other errors name have shifted
    }
  }
  return done;
}

/** Applies the imports to their files; gives the ones added, as `file: from M use name`. */
export function apply(items: Wanted[], dryRun = false, root: string = ROOT): string[] {
  const done: string[] = [];
  for (const [path, module, name] of items) {
    const full = isAbsolute(path) ? path : join(root, path);
    if (!existsSync(full)) continue;
    const lines = readLines(full);
    const next = addImport(lines, module, name);
    if (!same(next, lines)) {
      done.push(`${path}: from ${module} use ${name}`);
      if (!dryRun) writeFileSync(full, next.join("\n"));
    }
  }
  return done;
}

const USAGE = "usage: fix_dev.ts [-h] [--only ONLY] [--from SOURCE] [--dry-run] [target]";

class Usage extends Error {}

export function main(argv: string[]): number {
  let target: string | undefined;
  let only = "";
  let source: string | undefined;
  let dryRun = false;
  for (let i = 0; i < argv.length; i++) {
    let a = argv[i] ?? "";
    let value: string | undefined;
    const eq = a.indexOf("=");
    if (a.startsWith("--") && eq > 0) [a, value] = [a.slice(0, eq), a.slice(eq + 1)];
    const next = () => {
      const v = value ?? argv[++i];
      if (v === undefined) throw new Usage(`argument ${a}: expected one argument`);
      return v;
    };
    try {
      if (a === "-h" || a === "--help") {
        console.log(USAGE);
        return 0;
      } else if (a === "--only") only = next();
      else if (a === "--from") source = next();
      else if (a === "--dry-run") dryRun = true;
      else if (a.startsWith("-") || target !== undefined) throw new Usage(`unrecognized arguments: ${a}`);
      else target = a;
    } catch (e) {
      if (e instanceof Usage) return usage(e.message);
      throw e;
    }
  }
  if (source) {
    const text = readFileSync(source, "utf8").replace(/\r\n?/g, "\n");
    for (const line of [...apply(wanted(text), dryRun), ...applyOrder(misordered(text), dryRun)]) console.log(line);
    return 0;
  }
  if (!target) return usage("give a target, or --from");
  const seen = new Set<string>();
  for (let round = 0; round < 20; round++) {
    const text = run(target, only);
    let done = apply(wanted(text), dryRun);
    if (done.length === 0) done = applyOrder(misordered(text), dryRun);
    for (const line of done) console.log(line);
    if (done.length === 0 || dryRun || done.some((d) => seen.has(d))) break;
    for (const d of done) seen.add(d);
  }
  return 0;
}

function usage(message: string): number {
  console.error(`${USAGE}\nfix_dev.ts: error: ${message}`);
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
