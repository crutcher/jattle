#!/usr/bin/env bun
/**
 * How each conformance program's output is compared with Julia's: its `# compare:` modes, and the
 * normalisations they name (#1535; docs/design/fidelity.md, "Comparing output").
 *
 *     bun tools/typescript/src/compare.ts modes [--fallback MODES] FILE...
 *         each FILE's modes, a line each: the path, a tab, the modes. Exits 2 on a header it can't read.
 *     bun tools/typescript/src/compare.ts normalize [--fallback MODES] [--as PATH] [--without MODES] [--merged] FILE
 *         stdin, the output of a run of FILE, normalised by FILE's modes, to stdout. `--as`: the path the
 *         run named FILE by (its absolute path by default); `--without`: modes the caller applies its
 *         own way (binary_check.py puts paths back into the expectation); `--merged`: stdin is the
 *         merged stream, cut at its first `ERROR: ` (and refused if FILE isn't `merged`).
 *
 * MODES is a list such as "paths frames". The home directory for `paths` is `$HOME`.
 *
 * A program's `# compare:` header, or its folder's default (`tests/conformance/compare_defaults.txt`),
 * names its modes, and each mode is one named normalisation of the Relation class, applied to both
 * sides alike. This is the one copy: `tests/conformance/regenerate.sh`, `tools/shell/compare_julia.sh`
 * and `tools/python/binary_check.py` all use it through the command line above.
 *
 * The header is a comment among the program's first lines, before its first line of code:
 *
 *     # compare: paths frames
 *
 * Its modes, separated by spaces or commas:
 * - `exact`: nothing is normalised, byte for byte. Alone. A program with no header and no folder
 *   default is `exact`.
 * - `paths`: the program's own path, absolute or with `~` for the home directory, is written `FILE`.
 * - `frames`: a stack trace is cut, from `Stacktrace:` to the line before `in expression starting at`
 *   (Verne writes none; #1544 will keep the user's frames).
 * - `worlds`: in each `@world(NAME, a:b)`, each distinct number is renamed by its order of first
 *   appearance, `1`, `2`, … (#956). Julia's world numbers count every world the process made.
 * - `gensyms`: in each `gensym` name, `##123` or `##x#123`, each distinct number is renamed the same way.
 *   A closure's `#h##0` (a `##` after a name) isn't one, and keeps its number.
 * - `addresses`: each 16-digit hex number, `0x00007f…`, is renamed by its order of first appearance,
 *   written `0x` and the order in 16 hex digits. Any 16-digit hex value is renamed, so a program that
 *   prints one as a value is not `addresses`.
 * - `merged`: stdout and stderr also through one pipe, in the order they happen (#957), up to the first
 *   `ERROR: ` (Julia's report; it may follow output on the same line); recorded (as `.merged`) where
 *   that holds more than stdout alone.
 * - `structure` is reserved for structural result tests (#1537).
 *
 * A header names all of a program's modes: it replaces its folder's default.
 */
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { ROOT } from "../lib/toolkit.ts";

export const MODES = ["exact", "paths", "frames", "worlds", "gensyms", "addresses", "merged"] as const;
export type Mode = (typeof MODES)[number];

/** The modes not yet built, each with the issue that builds it. */
const RESERVED: Record<string, string> = { structure: "#1537" };

/** A header that can't be read, or a mode list that isn't one. */
export class BadModes extends Error {}

/** The modes of a list such as `paths frames` or `paths, frames`, checked. */
export function parseModes(text: string): Mode[] {
  const words = text.split(/[\s,]+/).filter((w) => w !== "");
  if (words.length === 0) throw new BadModes("no mode named");
  const modes: Mode[] = [];
  for (const w of words) {
    if (w in RESERVED) throw new BadModes(`\`${w}\` isn't built yet (${RESERVED[w]})`);
    if (!(MODES as readonly string[]).includes(w)) throw new BadModes(`no mode \`${w}\`: the modes are ${MODES.join(", ")}`);
    if (modes.includes(w as Mode)) throw new BadModes(`\`${w}\` named twice`);
    modes.push(w as Mode);
  }
  if (modes.includes("exact") && modes.length > 1) throw new BadModes("`exact` goes alone");
  return modes;
}

const HEADER = /^#\s*compare:(.*)$/;

/**
 * The modes a program's header names, or null if it has none. The header is a line `# compare: …`
 * among the comments and blank lines before the first line of code; a `# compare:` line after code is
 * refused, as a header in the wrong place.
 */
export function headerModes(source: string): Mode[] | null {
  let found: Mode[] | null = null;
  let code = false;
  for (const [i, line] of source.split("\n").entries()) {
    const m = HEADER.exec(line.trimEnd());
    if (m) {
      if (code) throw new BadModes(`line ${i + 1}: a \`# compare:\` header after the first line of code`);
      if (found) throw new BadModes(`line ${i + 1}: a second \`# compare:\` header`);
      found = parseModes(m[1] ?? "");
    } else if (line.trim() !== "" && !line.startsWith("#")) {
      code = true;
    }
  }
  return found;
}

/** Each folder's default modes, from `tests/conformance/compare_defaults.txt`, by its path from the root. */
export function folderDefaults(text?: string): Map<string, Mode[]> {
  const out = new Map<string, Mode[]>();
  const body = text ?? readFileSync(join(ROOT, "tests", "conformance", "compare_defaults.txt"), "utf8");
  for (const raw of body.split("\n")) {
    const line = raw.replace(/#.*/, "").trim();
    if (line === "") continue;
    const [folder, ...rest] = line.split(/\s+/);
    out.set(join("tests", "conformance", folder ?? ""), parseModes(rest.join(" ")));
  }
  return out;
}

/** A program's name from the root, for messages. */
const shown = (file: string) => (file.startsWith(ROOT + "/") ? file.slice(ROOT.length + 1) : file);

/**
 * A program's modes: its header's; else its folder's default, if it is in a conformance folder; else
 * `fallback` (`exact` unless a caller names another, as compare_julia.sh does for its ad hoc files).
 */
export function modesOf(file: string, fallback: Mode[] = ["exact"], defaults = folderDefaults()): Mode[] {
  let header: Mode[] | null;
  try {
    header = headerModes(readFileSync(file, "utf8"));
  } catch (e) {
    throw e instanceof BadModes ? new BadModes(`${shown(file)}: ${e.message}`) : e;
  }
  if (header) return header;
  const abs = file.startsWith("/") ? file : join(process.cwd(), file);
  const folder = dirname(abs).startsWith(ROOT + "/") ? dirname(abs).slice(ROOT.length + 1) : null;
  return (folder !== null && defaults.get(folder)) || fallback;
}

/** Where the program was run from: the path Julia and Verne name it by, and the home directory. */
export type Place = { path: string; home: string };

/**
 * Output, as bytes in a `latin1` string (each byte one character, so that no byte is lost), with the
 * normalisations of `modes`. `merged` here means the text is the merged stream: it is cut before its
 * first `ERROR: `.
 */
export function normalize(text: string, modes: Mode[], place: Place): string {
  let out = text;
  if (modes.includes("merged")) out = cutAtError(out);
  if (modes.includes("paths")) out = writePaths(out, place);
  if (modes.includes("frames")) out = cutFrames(out);
  if (modes.includes("worlds")) out = renameWorlds(out);
  if (modes.includes("gensyms")) out = renameGensyms(out);
  if (modes.includes("addresses")) out = renameAddresses(out);
  return out;
}

const bytes = (s: string) => Buffer.from(s, "utf8").toString("latin1");

/** `paths`: the program's path written `FILE`, in full and with `~` for the home directory. */
export function writePaths(text: string, { path, home }: Place): string {
  let out = text.split(bytes(path)).join("FILE");
  if (home !== "" && path.startsWith(home.replace(/\/$/, "") + "/")) {
    out = out.split(bytes("~" + path.slice(home.replace(/\/$/, "").length))).join("FILE");
  }
  return out;
}

/** `frames`: each `Stacktrace:` block cut, to the line before `in expression starting at` (or the end). */
export function cutFrames(text: string): string {
  const kept: string[] = [];
  let cutting = false;
  for (const line of text.split("\n")) {
    if (!cutting && line === "Stacktrace:") cutting = true;
    if (cutting && line.startsWith("in expression starting at ")) cutting = false;
    if (!cutting) kept.push(line);
  }
  return kept.join("\n");
}

/**
 * The merged stream before its first `ERROR: `: at the start of a line, or after output that didn't end
 * its line, as Julia's report follows a `print(1)` on the same line.
 */
export function cutAtError(text: string): string {
  const at = text.indexOf("ERROR: ");
  return at < 0 ? text : text.slice(0, at);
}

/** Each distinct number that `pattern`'s groups `n` match, renamed by its order of first appearance. */
function renameInOrder(text: string, pattern: RegExp, rename: (match: string, number: (n: string) => string) => string): string {
  const seen = new Map<string, number>();
  const number = (n: string) => {
    if (!seen.has(n)) seen.set(n, seen.size + 1);
    return String(seen.get(n));
  };
  return text.replace(pattern, (m) => rename(m, number));
}

/** `worlds`: `@world(NAME, a:b)`'s numbers renamed in order of first appearance (#956). */
export function renameWorlds(text: string): string {
  return renameInOrder(text, /@world\((.*?), (\d+):(\d+)\)/g, (m, number) =>
    m.replace(/, (\d+):(\d+)\)$/, (_, a: string, b: string) => `, ${number(a)}:${number(b)})`));
}

/** `gensyms`: `##123` and `##x#123`, not after a name, their numbers renamed in order of first appearance. */
export function renameGensyms(text: string): string {
  return renameInOrder(text, /(?<![A-Za-z0-9_!\x80-\xff])##(?:[A-Za-z0-9_!\x80-\xff]*#)?\d+/g, (m, number) =>
    m.replace(/\d+$/, (n) => number(n)));
}

/** `addresses`: 16-digit hex numbers renamed in order of first appearance, as `0x` and 16 hex digits. */
export function renameAddresses(text: string): string {
  return renameInOrder(text, /\b0x[0-9a-f]{16}\b/g, (m, number) => "0x" + Number(number(m)).toString(16).padStart(16, "0"));
}


const USAGE = `usage: bun tools/typescript/src/compare.ts modes [--fallback MODES] FILE...
       bun tools/typescript/src/compare.ts normalize [--fallback MODES] [--as PATH] [--without MODES] [--merged] FILE`;

type Options = { fallback: Mode[]; as: string | null; without: Mode[]; merged: boolean; files: string[] };

function options(argv: string[]): Options {
  const o: Options = { fallback: ["exact"], as: null, without: [], merged: false, files: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    const value = () => {
      const v = argv[++i];
      if (v === undefined) throw new BadModes(`${a} needs a value`);
      return v;
    };
    if (a === "--fallback") o.fallback = parseModes(value());
    else if (a === "--as") o.as = value();
    else if (a === "--without") o.without = parseModes(value());
    else if (a === "--merged") o.merged = true;
    else o.files.push(a);
  }
  return o;
}

export function main(argv: string[], stdin: () => Buffer = () => readFileSync(0)): number {
  const [command, ...rest] = argv;
  try {
    const o = options(rest);
    if (command === "modes" && o.files.length > 0) {
      for (const f of o.files) console.log(`${f}\t${modesOf(f, o.fallback).join(" ")}`);
      return 0;
    }
    if (command === "normalize" && o.files.length === 1) {
      const file = o.files[0] ?? "";
      let modes = modesOf(file, o.fallback);
      if (o.merged && !modes.includes("merged")) throw new BadModes(`${file} isn't \`merged\` (its modes are ${modes.join(" ")})`);
      if (!o.merged) modes = modes.filter((m) => m !== "merged");
      modes = modes.filter((m) => !o.without.includes(m));
      const place = { path: o.as ?? resolve(file), home: process.env.HOME ?? "" };
      process.stdout.write(Buffer.from(normalize(stdin().toString("latin1"), modes, place), "latin1"));
      return 0;
    }
  } catch (e) {
    if (e instanceof BadModes) {
      console.error(`error: ${e.message}`);
      return 2;
    }
    throw e;
  }
  console.error(USAGE);
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
