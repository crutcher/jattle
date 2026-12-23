#!/usr/bin/env bun
/**
 * Split the default case of answers by branch when a data type gains constructors (#656; ported from
 * `tools/python/split_default.py`, #829).
 *
 * A Rattle `match` with a default arm (`_ =>`) gives each answer by branch a fact `w.in_default-X.is`
 * whose alternatives are the constructors the arm covers, as a nested `Either`:
 * `| inl d ↦ … | inr (inl d) ↦ … | inr (inr d) ↦ …`. A new constructor that the arm also covers adds
 * one alternative, so every such `elim` must split its last one: `| inr^k d ↦ rhs` becomes
 * `| inr^k (inl d) ↦ rhs` and `| inr^(k+1) d ↦ rhs`. This does it to each list, the same right side in
 * both new alternatives.
 *
 *     bun tools/typescript/src/split_default.ts FILE...                     every `in_default` list, once
 *     bun tools/typescript/src/split_default.ts --name in_default-r FILE    only the lists of that fact
 *     bun tools/typescript/src/split_default.ts --times 2 FILE              two new constructors
 *
 * Only lists whose last alternative is a variable under `inr`s are split; any other shape is an error
 * that names where it is, and the file is left as it was.
 */
import { readFileSync, writeFileSync } from "node:fs";

// Python's `\w`, which knows Unicode letters and digits; JavaScript's knows only ASCII.
const WORD = String.raw`[\p{L}\p{N}_]`;

export class ShapeError extends Error {}

export function wrap(k: number, inner: string): string {
  return "inr (".repeat(k) + inner + ")".repeat(k);
}

/** The index of the `]` that closes the bracket opened just before `start`. */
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

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/** `text` with the last alternative of each matching `in_default` list split; and how many. */
export function splitOnce(text: string, name?: string): [string, number] {
  const fact = name !== undefined ? escape(name) : `in_default(?:${WORD}|-)*`;
  const pattern = new RegExp(String.raw`elim (?:${WORD}|[.\-])*\.?` + fact + String.raw`\.is \[`, "gu");
  const out: string[] = [];
  let pos = 0;
  let n = 0;
  for (const m of text.matchAll(pattern)) {
    if (m.index < pos) continue;
    const start = m.index + m[0].length;
    const end = close(text, start);
    const body = text.slice(start, end);
    let depth = 0;
    const bars: number[] = [];
    for (let j = 0; j < body.length; j++) {
      const c = body[j];
      if (c === "(" || c === "[") depth += 1;
      else if (c === ")" || c === "]") depth -= 1;
      else if (c === "|" && depth === 0) bars.push(j);
    }
    const lastBar = bars.at(-1);
    if (lastBar === undefined) throw new ShapeError(`no alternatives at offset ${m.index}`);
    const last = body.slice(lastBar);
    const pm = new RegExp(String.raw`^\|\s*((?:inr \()*)inr \(?(${WORD}+)\)?(\)*)\s*↦`, "u").exec(last);
    if (!pm || pm[2] === "inl" || pm[2] === "inr") {
      const line = text.slice(0, start + lastBar).split("\n").length;
      throw new ShapeError(`line ${line}: the last alternative isn't \`inr … x ↦\`: ${JSON.stringify(last.slice(0, 60))}`);
    }
    const k = (pm[1] ?? "").split("inr (").length - 1;
    const v = pm[2] ?? "";
    const rhs = last.slice(pm[0].length);
    const trimmed = rhs.trimEnd();
    const trail = rhs.slice(trimmed.length);
    const a = `| ${wrap(k, "inr (inl " + v + ")")} ↦${trimmed}`;
    const b = `| ${wrap(k + 1, "inr " + v)} ↦${trimmed}`;
    const before = body.slice(0, lastBar);
    const lineStart = before.lastIndexOf("\n");
    const newLast =
      lineStart >= 0 && before.slice(lineStart + 1).trim() === ""
        ? a + "\n" + before.slice(lineStart + 1) + b + trail
        : a + " " + b + trail;
    out.push(text.slice(pos, start) + before + newLast);
    pos = end;
    n += 1;
  }
  out.push(text.slice(pos));
  return [out.join(""), n];
}

export function split(text: string, name?: string, times = 1): [string, number] {
  let total = 0;
  for (let i = 0; i < times; i++) {
    const [next, n] = splitOnce(text, name);
    text = next;
    total += n;
  }
  return [text, total];
}

export function main(argv: string[]): number {
  let name: string | undefined;
  let times = 1;
  const files: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (a === "--name") name = argv[++i];
    else if (a === "--times") times = Number(argv[++i]);
    else if (a === "-h" || a === "--help") {
      console.log("usage: split_default.ts [--name FACT] [--times N] FILE...");
      return 0;
    } else files.push(a);
  }
  if (files.length === 0 || !Number.isInteger(times) || times < 1) {
    console.error("usage: split_default.ts [--name FACT] [--times N] FILE...");
    return 2;
  }
  for (const f of files) {
    let result: [string, number];
    try {
      result = split(readFileSync(f, "utf8"), name, times);
    } catch (e) {
      if (e instanceof ShapeError) {
        console.error(`${f}: ${e.message}`);
        return 1;
      }
      throw e;
    }
    writeFileSync(f, result[0]);
    console.log(`${f}: ${result[1]} alternatives split`);
  }
  return 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
