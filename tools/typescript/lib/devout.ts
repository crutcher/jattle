/**
 * The `.dev` output of a Rattle crate, parsed (#138; ported from Python, #829): its open goals, with the
 * facts each may use, and its other errors. `src/goals.ts` summarizes them, `src/fix_dev.ts` applies the
 * fixes its errors name, and `src/answer_unfolded.ts` answers some goals. The Python copy is retired
 * (#1713): this is the one.
 *
 *     import { parse, run } from "../lib/devout.ts";
 *     for (const item of parse(run("//crates/math/nat:nat", "add_"))) ...
 */
import { spawnSync } from "node:child_process";
import { pyStrip, ROOT, splitLines, WORD } from "./toolkit.ts";

export const ANSI = /\x1b\[[0-9;]*m/g;

/** A goal: its name, its line, its claim, the facts it may use (each with its field paths), and its text. */
export type Goal = { goal: string; line: string; claim: string; facts: Map<string, string[]>; block: string[] };

export type Item = { kind: "goals"; fn: string; loc: string; goals: Goal[] } | { kind: "error"; text: string };

/** The .dev output of a target, without colour. */
export function run(target: string, only?: string | null): string {
  const args = ["run", target + ".dev", "--", ...(only ? ["--only", only] : [])];
  const done = spawnSync("bazel", args, { cwd: ROOT, encoding: "utf8", maxBuffer: 1 << 30 });
  return ((done.stdout ?? "") + (done.stderr ?? "")).replace(ANSI, "");
}

/** Splits `text` at `sep` where no bracket is open. */
export function topLevel(text: string, sep = ";"): string[] {
  const parts: string[] = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < text.length; i++) {
    const c = text[i] ?? "";
    if ("{([⟦".includes(c)) depth += 1;
    else if ("})]⟧".includes(c)) depth -= 1;
    else if (c === sep && depth === 0) {
      parts.push(text.slice(start, i));
      start = i + 1;
    }
  }
  parts.push(text.slice(start));
  return parts.map(pyStrip).filter((p) => p !== "");
}

const NAME = new RegExp(`^(?:${WORD}|-)+$`, "u");
const bare = (prefix: string) => (prefix ? [prefix.replace(/\.+$/, "")] : []);

/** The field paths of a record type `{ a : T; b : { c : U; } }`, or of a clause list `⟦value : ..; trimmed : ..⟧`. */
export function fields(body: string, prefix = ""): string[] {
  body = pyStrip(body);
  if (body.startsWith("⟦")) {
    const close = body.indexOf("⟧");
    const inner = close >= 0 ? body.slice(1, close) : body.slice(1);
    const names = topLevel(inner).map((p) => pyStrip(p.split(" : ")[0] ?? ""));
    if (names.length > 1 && names.every((n) => NAME.test(n))) return names.map((n) => prefix + n);
    return bare(prefix);
  }
  if (!body.startsWith("{")) return bare(prefix);
  const close = body.lastIndexOf("}");
  const inner = close >= 0 ? body.slice(1, close) : body.slice(1);
  const out: string[] = [];
  for (const part of topLevel(inner)) {
    const colon = part.indexOf(" : ");
    if (colon < 0) {
      if (NAME.test(part)) out.push(prefix + part);
      continue;
    }
    const name = pyStrip(part.slice(0, colon));
    if (!NAME.test(name)) continue;
    const typ = pyStrip(part.slice(colon + 3));
    if (typ.startsWith("{") || typ.startsWith("⟦")) {
      const sub = fields(typ, prefix + name + ".");
      out.push(...(sub.length ? sub : [prefix + name]));
    } else out.push(prefix + name);
  }
  return out;
}

const FACT = new RegExp(`^ {6}((?:${WORD}|-)+) : (.*)$`, "u");
const GOAL = new RegExp(`^ {4}goal ((?:${WORD}|-)+), line (\\d+) : (.*)$`, "u");
const ERROR = new RegExp("^error: `((?:" + WORD + "|-)+)` has goals that its tactic doesn't prove", "u");
const SKIP = new Set(["this-call", "target", "target-width", "wide_words"]);

/** Python's `str.lstrip(chars)`. */
const lstrip = (s: string, chars: string) => {
  let i = 0;
  while (i < s.length && chars.includes(s[i] ?? "")) i++;
  return s.slice(i);
};

/** The open goals of each function, with their facts, and the other errors, in order. */
export function parse(text: string): Item[] {
  const lines = splitLines(text);
  const items: Item[] = [];
  let i = 0;
  while (i < lines.length) {
    const line = lines[i] ?? "";
    const m = ERROR.exec(line);
    if (m) {
      const fn = m[1] ?? "";
      const next = lines[i + 1];
      const loc = next !== undefined ? pyStrip(lstrip(pyStrip(next), "-> ")) : "";
      const facts = new Map<string, string[]>();
      const goals: Goal[] = [];
      const block: string[] = [];
      i += 1;
      while (i < lines.length && !(lines[i] ?? "").startsWith("error") && !(lines[i] ?? "").includes("answer each goal")) {
        const l = lines[i] ?? "";
        block.push(l);
        const g = GOAL.exec(l);
        const f = FACT.exec(l);
        if (g) goals.push({ goal: g[1] ?? "", line: g[2] ?? "", claim: g[3] ?? "", facts: new Map(facts), block: [...block] });
        else if (pyStrip(l).startsWith("-- no longer known:")) {
          for (const gone of l.slice(l.indexOf(":") + 1).split(",")) facts.delete(pyStrip(gone));
        } else if (f && !SKIP.has(f[1] ?? "")) {
          const name = f[1] ?? "";
          const paths = fields(f[2] ?? "", name + ".");
          facts.set(name, paths.length ? paths : [name]);
        }
        i += 1;
      }
      items.push({ kind: "goals", fn, loc, goals });
      continue;
    }
    if (line.startsWith("error")) {
      const chunk = [line];
      i += 1;
      while (i < lines.length && !(lines[i] ?? "").startsWith("error") && pyStrip(lines[i] ?? "")) {
        chunk.push(lines[i] ?? "");
        i += 1;
      }
      items.push({ kind: "error", text: chunk.join("\n") });
      continue;
    }
    i += 1;
  }
  return items;
}
