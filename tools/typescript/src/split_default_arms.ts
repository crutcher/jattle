#!/usr/bin/env bun
/**
 * Reshapes positional default-arm proofs when a data type gains a constructor at its end (#740; ported
 * from `tools/python/split_default_arms.py`, #829).
 *
 *     bun tools/typescript/src/split_default_arms.ts [--pattern REGEX] [--at LINE]... FILE...
 *     bun tools/typescript/src/split_default_arms.ts --insert POS --at LINE... FILE...
 *
 * A proof that matches on a value's constructors through a generated `…in_default….is` fact cases on a
 * sum, `inl` for each named constructor and `inr^k x` for the rest. When the type gains a constructor
 * (a new `Value` or `Exception` variant: #653, #771, #792), the sum grows by one, and each such `elim`'s
 * last alternative `inr^k x ↦ rhs` must split into `inr^(k-1) (inr (inl x)) ↦ rhs` and
 * `inr^(k+1) x ↦ rhs`, the same right side in both. This does that for every `elim FACT [` whose fact
 * matches `--pattern` (default: any `…in_default….is`), keeping each list's layout, and prints how many
 * lists it split in each file. `--at LINE` (repeatable) splits only the lists whose `elim` starts on those
 * lines: a file can case on two types' defaults under one fact name, and only the grown type's lists
 * split (the trial names their lines). Run it, then the crates' trials: an arm whose right side used the
 * old shape needs a hand fix, and the trial says where.
 *
 * `--insert POS` is for a constructor matched in the middle of a `match`, whose branch list
 * (`elim known.match-r.branch [ … ]`, at the `--at` lines) gains an alternative at position `POS`
 * (from 0): each later alternative's `inr^k (inl x)` becomes `inr^(k+1) (inl x)`, the last `inr^k x`
 * becomes `inr^(k+1) x`, and the new one is `inr^POS (inl x) ↦ grind`, for the trial to refine.
 *
 * `--pattern` is a regular expression; its `\w` means a Unicode word character, as in Python. A list of
 * another shape is an error that names where it is, and that file is left as it was.
 */
import { readFileSync, writeFileSync } from "node:fs";

// Python's `\w`, which knows Unicode letters and digits; JavaScript's knows only ASCII.
const WORD_CHARS = String.raw`\p{L}\p{N}_`;
const WORD = `[${WORD_CHARS}]`;

export const DEFAULT_PATTERN = String.raw`[\w.\-]*in_default[\w\-]*\.is`;

export class ShapeError extends Error {}

/** A Python regex's `\w` written for JavaScript's `u` flag, inside a class or out. */
export function unicodeWords(pattern: string): string {
  let out = "";
  let inClass = false;
  for (let i = 0; i < pattern.length; i++) {
    const c = pattern[i];
    if (c === "\\") {
      const d = pattern[i + 1] ?? "";
      out += d === "w" ? (inClass ? WORD_CHARS : WORD) : c + d;
      i += 1;
    } else {
      if (c === "[" && !inClass) inClass = true;
      else if (c === "]" && inClass) inClass = false;
      out += c;
    }
  }
  return out;
}

/** `inr (` k times around `inner`. */
export function wrap(k: number, inner: string): string {
  return "inr (".repeat(k) + inner + ")".repeat(k);
}

/** The positions of the `|` that separate a list's alternatives, outside any bracket. */
export function topLevelBars(body: string): number[] {
  let depth = 0;
  const bars: number[] = [];
  for (let j = 0; j < body.length; j++) {
    const c = body[j];
    if (c === "(" || c === "[") depth += 1;
    else if (c === ")" || c === "]") depth -= 1;
    else if (c === "|" && depth === 0) bars.push(j);
  }
  return bars;
}

/** The index of the bracket that closes the one opened just before `start`. */
function close(text: string, start: number): number {
  let depth = 1;
  let i = start;
  while (depth > 0) {
    const c = text[i];
    if (c === undefined) throw new ShapeError(`an unclosed bracket from offset ${start}`);
    if (c === "(" || c === "[") depth += 1;
    else if (c === ")" || c === "]") depth -= 1;
    i += 1;
  }
  return i - 1;
}

/** The 1-based line of offset `at`. */
const lineOf = (text: string, at: number) => text.slice(0, at).split("\n").length;

// Python's whitespace (`str.isspace`, and `\s`): JavaScript's `\s` also counts U+FEFF, and leaves out
// U+001C to U+001F and U+0085.
const SPACE = String.raw`[\t\n\v\f\r\x1c-\x20\x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]`;
const TRAILING_SPACE = new RegExp(SPACE + "+$", "u");
const ALL_SPACE = new RegExp("^" + SPACE + "*$", "u");

/** Python's `str.rstrip()`. */
const rstrip = (s: string) => s.replace(TRAILING_SPACE, "");

/** `text` with each matching `elim`'s last alternative split in two, and how many it split. */
export function split(text: string, pattern: string = DEFAULT_PATTERN, lines?: Set<number>): [string, number] {
  const elim = new RegExp("elim " + unicodeWords(pattern) + String.raw` \[`, "gu");
  const lastArm = new RegExp(String.raw`^\|${SPACE}*((?:inr \()*)inr (${WORD}+)(\)*)${SPACE}*↦`, "u");
  const out: string[] = [];
  let pos = 0;
  let n = 0;
  for (const m of text.matchAll(elim)) {
    if (m.index < pos) continue;
    if (lines !== undefined && !lines.has(lineOf(text, m.index))) continue;
    const start = m.index + m[0].length;
    const end = close(text, start);
    const body = text.slice(start, end);
    const lastBar = topLevelBars(body).at(-1);
    if (lastBar === undefined) throw new ShapeError(`line ${lineOf(text, m.index)}: no alternatives in the list`);
    const last = body.slice(lastBar);
    const pm = lastArm.exec(last);
    if (!pm) {
      throw new ShapeError(
        `line ${lineOf(text, start + lastBar)}: the last alternative isn't \`inr^k x ↦ …\`: ${JSON.stringify(last.slice(0, 80))}`,
      );
    }
    const k = (pm[1] ?? "").split("inr (").length - 1;
    const v = pm[2] ?? "";
    const rhs = last.slice(pm[0].length);
    const trimmed = rstrip(rhs);
    const trail = rhs.slice(trimmed.length);
    const a = `| ${wrap(k, "inr (inl " + v + ")")} ↦${trimmed}`;
    const b = `| ${wrap(k + 1, "inr " + v)} ↦${trimmed}`;
    const before = body.slice(0, lastBar);
    const lineStart = before.lastIndexOf("\n");
    const indent = before.slice(lineStart + 1);
    const newLast = lineStart >= 0 && ALL_SPACE.test(indent) ? a + "\n" + indent + b + trail : a + " " + b + trail;
    out.push(text.slice(pos, start) + before + newLast);
    pos = end;
    n += 1;
  }
  out.push(text.slice(pos));
  return [out.join(""), n];
}

const ARM = new RegExp(String.raw`^\|${SPACE}*((?:inr \()*)(inl |inr )?(${WORD}+)(\)*)${SPACE}*↦`, "u");

/** `text` with the lists at `lines` given a new alternative at `position`, and how many it changed. */
export function insert(text: string, lines: Set<number>, position: number): [string, number] {
  const elim = new RegExp(String.raw`elim [${WORD_CHARS}.\-]+ \[`, "gu");
  const out: string[] = [];
  let pos = 0;
  let n = 0;
  for (const m of text.matchAll(elim)) {
    if (m.index < pos || !lines.has(lineOf(text, m.index))) continue;
    const start = m.index + m[0].length;
    const end = close(text, start);
    const body = text.slice(start, end);
    const bars = [...topLevelBars(body), body.length];
    const alts = bars.slice(0, -1).map((b, j) => body.slice(b, bars[j + 1]));
    if (position >= alts.length) {
      throw new ShapeError(`line ${lineOf(text, m.index)}: the list has ${alts.length} alternatives`);
    }
    const newAlts: string[] = [];
    alts.forEach((alt, j) => {
      const am = ARM.exec(alt);
      if (!am) throw new ShapeError(`not an \`inr^k (inl x)\` alternative: ${JSON.stringify(alt.slice(0, 80))}`);
      const k = (am[1] ?? "").split("inr (").length - 1;
      const tag = am[2] ?? "";
      const v = am[3] ?? "";
      if (j === position) {
        const gap = alt.includes("\n") ? alt.slice(rstrip(alt).length) : " ";
        newAlts.push("| " + "inr (".repeat(position) + "inl " + v + ")".repeat(position) + " ↦ grind" + gap);
      }
      if (j >= position) {
        // `inr^k (X)`, with `X` one of `inl v`, `inr v` and `v`, gains one `inr`.
        alt = "| " + "inr (".repeat(k + 1) + tag + v + ")".repeat(k + 1) + " ↦" + alt.slice(am[0].length);
      }
      newAlts.push(alt);
    });
    out.push(text.slice(pos, start) + body.slice(0, bars[0]) + newAlts.join(""));
    pos = end;
    n += 1;
  }
  out.push(text.slice(pos));
  return [out.join(""), n];
}

const USAGE = "usage: split_default_arms.ts [--pattern REGEX] [--at LINE]... [--insert POS] FILE...";

export function main(argv: string[]): number {
  let pattern = DEFAULT_PATTERN;
  let position: number | undefined;
  const at: number[] = [];
  const files: string[] = [];
  const int = (s: string | undefined) => (s !== undefined && /^[+-]?\d+$/.test(s.trim()) ? Number(s) : NaN);
  for (let i = 0; i < argv.length; i++) {
    let a = argv[i] ?? "";
    let value: string | undefined;
    const eq = a.indexOf("=");
    if (a.startsWith("--") && eq > 0) [a, value] = [a.slice(0, eq), a.slice(eq + 1)];
    const next = () => value ?? argv[++i];
    if (a === "-h" || a === "--help") {
      console.log(USAGE);
      return 0;
    } else if (a === "--pattern") {
      const p = next();
      if (p === undefined) return usage("--pattern needs a value");
      pattern = p;
    } else if (a === "--at" || a === "--insert") {
      const v = int(next());
      if (Number.isNaN(v)) return usage(`${a} needs an integer`);
      if (a === "--at") at.push(v);
      else position = v;
    } else if (a === "--") {
      files.push(...argv.slice(i + 1));
      break;
    } else if (a.startsWith("-") && a !== "-") {
      return usage(`unrecognized argument: ${a}`);
    } else files.push(a);
  }
  if (files.length === 0) return usage("FILE is required");
  if (position !== undefined && at.length === 0) return usage("--insert needs --at");
  for (const f of files) {
    let result: [string, number];
    try {
      const text = readFileSync(f, "utf8");
      result = position !== undefined ? insert(text, new Set(at), position) : split(text, pattern, at.length ? new Set(at) : undefined);
    } catch (e) {
      if (e instanceof ShapeError) {
        console.error(`${f}: ${e.message}`);
        return 1;
      }
      throw e;
    }
    writeFileSync(f, result[0]);
    console.log(`${f} ${result[1]} ${position !== undefined ? "lists given an alternative" : "lists split"}`);
  }
  return 0;
}

function usage(message: string): number {
  console.error(`${USAGE}\nsplit_default_arms.ts: error: ${message}`);
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
