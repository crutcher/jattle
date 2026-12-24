/**
 * The ladder's rewriting passes (#1021, #1068, #977), each driven by the build and each checked: every
 * rewrite keeps each check exactly as many times as before and every line of a multi-line literal as
 * it was, and any failure restores the files. `ladder.ts` runs them:
 *
 *     ladder.ts unmark-panics CRATE   drop `panics_only_if { ⊤ }` where the build doesn't need it
 *     ladder.ts unmark-partial CRATE  drop `#[partial]` from test helpers the build proves total
 *     ladder.ts strict CRATE          climb `check_partial` bodies to `check` where they prove
 *     ladder.ts split CRATE           split a partial test into a strict body and a partial one
 *
 * A pass reads the build's errors: a function's goals (`error: \`NAME\` has goals`), the file and line
 * of each goal (from the error's `-->`), and a compile error's location, which names the function
 * that holds it.
 */
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import type { Crate } from "./ladder.ts";
import { CHECK_NAMES } from "./checks.ts";

// ---- Text: literals and checks

/** Whether a string literal is still open at the end of `line`, given whether one was at its start. */
export function inStringAfter(line: string, inside: boolean): boolean {
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (inside) {
      if (c === "\\") { i++; continue; }
      if (c === '"') inside = false;
    } else {
      if (c === "/" && line[i + 1] === "/") break;
      if (c === "'") {
        const m = /^'(\\.|[^\\'])'/.exec(line.slice(i, i + 4));
        if (m) { i += m[0].length - 1; continue; }
      }
      if (c === '"') inside = true;
    }
  }
  return inside;
}

/** The continuation lines of `text`'s multi-line literals: lines a rewrite must leave as they are. */
export function literalLines(text: string): string[] {
  const out: string[] = [];
  let inside = false;
  for (const line of text.split("\n")) {
    const was = inside;
    inside = inStringAfter(line, inside);
    if (was) out.push(line);
  }
  return out;
}

// Every check in checks.ts's table, and a runner log's own `expect`.
const CHECK_ALT = `(?:${CHECK_NAMES.join("|")})!|log\\.expect\\(`;
const CHECK = new RegExp(CHECK_ALT);
const CHECK_LINE = new RegExp(`(${CHECK_ALT})[^\\n]*`, "g");

/** The multiset of `text`'s check lines. */
export function checks(text: string): Map<string, number> {
  const out = new Map<string, number>();
  for (const m of text.matchAll(CHECK_LINE)) {
    const k = m[0].trim();
    out.set(k, (out.get(k) ?? 0) + 1);
  }
  return out;
}

/** Why `after` isn't a safe rewrite of `before`, or null: a check lost or doubled, a literal changed. */
export function unsafeRewrite(before: string, after: string): string | null {
  const a = checks(before), b = checks(after);
  for (const [k, n] of a) if ((b.get(k) ?? 0) !== n) return `the check \`${k.slice(0, 60)}\` appears ${b.get(k) ?? 0} times, not ${n}`;
  for (const [k] of b) if (!a.has(k)) return `a new check \`${k.slice(0, 60)}\``;
  const kept = new Set(after.split("\n"));
  for (const l of literalLines(before)) if (!kept.has(l)) return `a literal's line changed: \`${l.trim().slice(0, 60)}\``;
  return null;
}

// ---- Functions in a file

/** The line span [start, end] of the function named `name`, its attributes and doc comments included. */
export function fnSpan(lines: string[], name: string): [number, number, number] | null {
  const i = lines.findIndex((l) => new RegExp(`\\bfn ${name}\\b\\s*[<(]`).test(l));
  if (i < 0) return null;
  let s = i;
  while (s > 0 && /^\s*(#\[|\/\/\/)/.test(lines[s - 1] ?? "")) s--;
  let j = i;
  while (j < lines.length && !((lines[j] ?? "").trim() === "{" || (lines[j] ?? "").trimEnd().endsWith("{"))) j++;
  let depth = 0;
  for (let k = j; k < lines.length; k++) {
    const l = lines[k] ?? "";
    depth += (l.match(/\{/g) ?? []).length - (l.match(/\}/g) ?? []).length;
    if (depth === 0) return [s, i, k];
  }
  return null;
}

/** The name of the function whose text holds line `n` (1-based) of `lines`. */
export function fnAt(lines: string[], n: number): string | null {
  for (let i = Math.min(n, lines.length) - 1; i >= 0; i--) {
    const m = /\bfn (\w+)\s*[<(]/.exec(lines[i] ?? "");
    if (m) return m[1] ?? null;
  }
  return null;
}

// ---- The build

const ANSI = /\x1b\[[0-9;]*m/g;

export type Built = { ok: boolean; output: string };

export function build(crate: Crate): Built {
  const r = spawnSync("bazel", ["build", `//${crate.pkg}:${crate.name}`], { encoding: "utf8", maxBuffer: 1 << 28 });
  const output = ((r.stdout ?? "") + (r.stderr ?? "")).replace(ANSI, "");
  return { ok: r.status === 0 && !output.includes("did NOT complete"), output };
}

/** The functions the build names: those with goals, and those that hold a compile error. */
export function named(output: string): Set<string> {
  const out = new Set<string>();
  for (const m of output.matchAll(/^error: `([^`]+)` has goals/gm)) {
    const full = (m[1] ?? "").split("-closure-")[0] ?? "";
    const parts = full.split("-");
    out.add(parts[parts.length - 1] ?? full);
  }
  for (const m of output.matchAll(/^error: (?!`[^`]+` has goals)[^\n]*\n\s*-->\s+([^:\s]+):(\d+):/gm)) {
    const f = m[1] ?? "";
    if (!existsSync(f)) continue;
    const name = fnAt(readFileSync(f, "utf8").split("\n"), Number(m[2]));
    if (name) out.add(name);
  }
  return out;
}

/**
 * For each file, the lines of the build's goals that `goal` matches (its group 1 is the line), each
 * under its error's `-->` file. By default every goal.
 */
export function goalLines(output: string, goal: RegExp = /^\s+goal .*, line (\d+)\s*:/): Map<string, Set<number>> {
  const out = new Map<string, Set<number>>();
  let file: string | null = null;
  for (const line of output.replace(ANSI, "").split("\n")) {
    const at = /^\s*-->\s+([^:\s]+):\d+:\d+/.exec(line);
    if (at) { file = at[1] ?? null; continue; }
    const g = goal.exec(line);
    if (g && file !== null) {
      const set = out.get(file) ?? new Set<number>();
      set.add(Number(g[1]));
      out.set(file, set);
    }
  }
  return out;
}

// ---- The passes

export type Files = Map<string, string>; // path → text

export function crateFiles(crate: Crate): string[] {
  const r = spawnSync("git", ["ls-files", `${crate.pkg}/src`], { encoding: "utf8" });
  return r.stdout.split("\n").filter((f) => f.endsWith(".rt"));
}

function read(files: string[]): Files {
  return new Map(files.map((f) => [f, readFileSync(f, "utf8")]));
}

function write(files: Files) {
  for (const [f, t] of files) writeFileSync(f, t);
}

/**
 * Applies `rewrite` to each file, checks each result is safe, then repeats: build, and give back to each
 * function the build names its text from `original` (by `giveBack`), until the build passes. Restores
 * everything on any other failure. Gives the names given back, or null on failure.
 */
export function drive(crate: Crate, rewrite: (text: string, file: string) => string,
  giveBack: (current: string, original: string, name: string) => string | null, rounds = 12): { back: string[]; changed: number } | null {
  const files = crateFiles(crate);
  const original = read(files);
  const next: Files = new Map();
  for (const [f, t] of original) {
    const r = rewrite(t, f);
    const why = unsafeRewrite(t, r);
    if (why) { console.error(`${f}: ${why}; the pass leaves it`); next.set(f, t); } else next.set(f, r);
  }
  write(next);
  const back = new Set<string>();
  for (let round = 0; round < rounds; round++) {
    const { ok, output } = build(crate);
    if (ok) {
      let changed = 0;
      for (const f of files) if (readFileSync(f, "utf8") !== original.get(f)) changed++;
      return { back: [...back].sort(), changed };
    }
    const names = [...named(output)].filter((n) => !back.has(n));
    let gave = 0;
    for (const f of files) {
      let text = readFileSync(f, "utf8");
      for (const n of names) {
        const r = giveBack(text, original.get(f) ?? "", n);
        if (r !== null && r !== text) { text = r; gave++; back.add(n); }
      }
      writeFileSync(f, text);
    }
    if (gave === 0) {
      write(original);
      console.error(`${crate.pkg}: the build fails for a reason no pass gives back:\n` +
        output.split("\n").filter((l) => l.startsWith("error")).slice(0, 6).join("\n"));
      return null;
    }
  }
  write(original);
  console.error(`${crate.pkg}: still failing after ${rounds} rounds; restored`);
  return null;
}

/** Gives function `name` back its text from `original`, in `current`. */
export function restoreFn(current: string, original: string, name: string): string | null {
  const cl = current.split("\n"), ol = original.split("\n");
  const a = fnSpan(cl, name), b = fnSpan(ol, name);
  if (!a || !b) return null;
  cl.splice(a[0], a[2] - a[0] + 1, ...ol.slice(b[0], b[2] + 1));
  return cl.join("\n");
}

/** Every `panics_only_if { ⊤ }` line of a test file, dropped. */
export function dropPanicMarks(text: string, file: string): string {
  if (!/test/.test(file) && !text.includes("#[cfg(test)]")) return text;
  return text.split("\n").filter((l) => l.trim() !== "panics_only_if { ⊤ }").join("\n");
}

/**
 * `#[partial]` dropped from helpers that do no I/O, aren't recursive (a size can't be written for them
 * here), and aren't trait methods: in test files, or with `lib` in library files too, as when a feature's
 * new code has broken totality along the spine and it's chased back up.
 */
export function dropPartialMarks(text: string, file: string, lib = false): string {
  if (!lib && !/test/.test(file) && !text.includes("#[cfg(test)]")) return text;
  const lines = text.split("\n");
  const out: string[] = [];
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i] ?? "";
    if (l.trim() === "#[partial]") {
      let j = i + 1;
      while (j < lines.length && (lines[j] ?? "").trim().startsWith("#[")) j++;
      const near = lines.slice(Math.max(0, i - 3), j).join("\n");
      const m = /^\s*(?:pub )?fn (\w+)/.exec(lines[j] ?? "");
      if (m && !near.includes("#[test]")) {
        const name = m[1] ?? "";
        const span = fnSpan(lines, name);
        const sig = span ? lines.slice(span[1], span[2] + 1).join("\n") : "";
        const sigLines = sig.split("\n");
        const bodyAt = sigLines.findIndex((x, k) => x.trim() === "{" || (k === 0 && x.trimEnd().endsWith("{")));
        const head = sigLines.slice(0, bodyAt < 0 ? 1 : bodyAt).join("\n");
        const body = sigLines.slice(bodyAt < 0 ? 1 : bodyAt + 1).join("\n");
        const recursive = new RegExp(`\\b${name}\\(`).test(body);
        const trait = ["holds", "draw", "matches", "describe", "explain", "show"].includes(name);
        const io = /\b(always|requires|ensures) io\b/.test(head);
        if (!recursive && !trait && !io) continue; // drop the mark
      }
    }
    out.push(l);
  }
  return out.join("\n");
}

/** Gives `#[partial]` back to the helper `name`. */
export function markPartial(current: string, original: string, name: string): string | null {
  return restoreFn(current, original, name);
}

const PARTIAL_HEAD = /\.check_partial\((\|[^|]*\|\s*-> Result<\(\), Failure>)\s*\{/g;

/** Every partial runner body as a strict one (`check`, with `total_if { ⊤ }`). */
export function toStrict(text: string): string {
  return text
    .replace(PARTIAL_HEAD, (_, head) => `.check(${head}\n        total_if { ⊤ }\n    {`)
    .replace(/check_types_partial\((Env::new\(\), \|[^|]*\|\s*-> Result<\(\), Failure>)\s*\{/g,
      (_, head) => `check_types(${head}\n        total_if { ⊤ }\n    {`);
}

// ---- Splitting a test's body

/** The top-level statements of a body: lists of line indices. */
export function statements(body: string[]): number[][] {
  const out: number[][] = [];
  let cur: number[] = [];
  let depth = 0;
  body.forEach((l, i) => {
    cur.push(i);
    depth += (l.match(/[{([]/g) ?? []).length - (l.match(/[})\]]/g) ?? []).length;
    const s = l.trimEnd();
    if (depth <= 0 && (s.endsWith(";") || s.endsWith("}") || s === "")) { out.push(cur); cur = []; depth = 0; }
  });
  if (cur.length) out.push(cur);
  return out;
}

/** The names a statement binds, if it is a `let`. */
export function bound(text: string): string[] {
  const m = /^\s*let\s+([\s\S]*?)\s*(?::[^=]*)?=(?!=)/.exec(text);
  if (!m) return [];
  return [...(m[1] ?? "").matchAll(/\b[a-z_][A-Za-z0-9_]*\b/g)].map((x) => x[0]).filter((w) => !["mut", "ref", "_"].includes(w));
}

/**
 * Splits a body by taint: a statement on a faulted line is tainted, and taints every variable it binds or
 * touches; a statement that uses a tainted variable is tainted. The strict half takes the untainted
 * statements; the partial half the untainted setup (statements with no check) and the tainted ones.
 * Null when there's nothing to split: no tainted check, or no untainted check.
 */
export function splitBody(body: string[], faulted: (index: number) => boolean): { strict: string[]; partial: string[] } | null {
  const stmts = statements(body);
  const tainted = new Set<number>(), tvars = new Set<string>(), seen = new Set<string>();
  stmts.forEach((st, si) => {
    const text = st.map((j) => body[j] ?? "").join("\n");
    const names = bound(text);
    const uses = (v: string) => new RegExp(`\\b${v}\\b`).test(text);
    if (st.some(faulted) || [...tvars].some(uses)) {
      tainted.add(si);
      for (const v of seen) if (uses(v)) tvars.add(v);
      for (const v of names) tvars.add(v);
    }
    for (const v of names) seen.add(v);
  });
  const isCheck = (st: number[]) => st.some((j) => CHECK.test(body[j] ?? ""));
  const isOk = (st: number[]) => st.length === 1 && (body[st[0] ?? 0] ?? "").trim() === "Ok(())";
  // a statement that binds only tainted names is setup for the partial half alone
  const onlyTainted = (st: number[]) => { const b = bound(st.map((j) => body[j] ?? "").join("\n")); return b.length > 0 && b.every((v) => tvars.has(v)); };
  const strictSt = stmts.filter((st, si) => !tainted.has(si) && !isOk(st) && !onlyTainted(st));
  const partialSt = stmts.filter((st, si) => (tainted.has(si) || !isCheck(st)) && !isOk(st));
  if (!stmts.some((st, si) => tainted.has(si) && isCheck(st))) return null;
  if (!strictSt.some(isCheck)) return null;
  const lines = (sts: number[][]) => sts.flatMap((st) => st.map((j) => body[j] ?? ""));
  return { strict: lines(strictSt), partial: lines(partialSt) };
}

const ONE_PARTIAL = /^(\s*)Env::new\(\)\.check_partial\((\|[^|]*\|\s*-> Result<\(\), Failure>)\s*\{\s*$/;

/** The partial bodies that are a test's only runner: [header line, closing line], into `lines`. */
export function lonePartials(lines: string[]): [number, number][] {
  const out: [number, number][] = [];
  lines.forEach((l, i) => {
    if (!ONE_PARTIAL.test(l)) return;
    let depth = 0;
    for (let k = i; k < lines.length; k++) {
      const x = lines[k] ?? "";
      depth += (x.match(/\{/g) ?? []).length - (x.match(/\}/g) ?? []).length;
      if (depth === 0) {
        const body = lines.slice(i + 1, k);
        if (/^\s*\}\)\.finish\(\)\s*$/.test(x) && !body.some((b) => b.includes("Env::new()") || b.includes("check_partial("))) out.push([i, k]);
        return;
      }
    }
  });
  return out;
}

/** `text` with each lone partial body made strict, and for each output line the original line it came from. */
export function strictMapped(text: string): { text: string; from: (number | null)[] } {
  const lines = text.split("\n");
  const heads = new Set(lonePartials(lines).map(([i]) => i));
  const out: string[] = [], from: (number | null)[] = [];
  lines.forEach((l, i) => {
    const m = heads.has(i) ? ONE_PARTIAL.exec(l) : null;
    if (m) {
      out.push(`${m[1]}Env::new().check(${m[2]}`, `${m[1]}    total_if { ⊤ }`, `${m[1]}{`);
      from.push(i, null, null);
    } else { out.push(l); from.push(i); }
  });
  return { text: out.join("\n"), from };
}

/** Splits each lone partial body of `text` by the faulted original lines. */
export function splitText(text: string, faulted: Set<number>): { text: string; split: number } {
  const lines = text.split("\n");
  const spans = lonePartials(lines);
  let split = 0;
  for (const [i, k] of [...spans].reverse()) {
    const m = ONE_PARTIAL.exec(lines[i] ?? "");
    if (!m) continue;
    const ind = m[1] ?? "", head = m[2] ?? "";
    const body = lines.slice(i + 1, k);
    const parts = splitBody(body, (j) => faulted.has(i + 1 + j));
    if (!parts) continue;
    const block = [`${ind}Env::new().check(${head}`, `${ind}    total_if { ⊤ }`, `${ind}{`, ...parts.strict, `${ind}    Ok(())`,
      `${ind}})`, `${ind}.and(Env::new().check_partial(${head} {`, ...parts.partial, `${ind}    Ok(())`, `${ind}}))`, `${ind}.finish()`];
    lines.splice(i, k - i + 1, ...block);
    split++;
  }
  return { text: lines.join("\n"), split };
}

/** The split pass: the strict build's goals name the faulted lines; each split that doesn't build goes back. */
export function splitPass(crate: Crate): { split: number; back: string[] } | null {
  const files = crateFiles(crate);
  const original = read(files);
  const maps = new Map<string, (number | null)[]>();
  for (const [f, t] of original) {
    const s = strictMapped(t);
    maps.set(f, s.from);
    writeFileSync(f, s.text);
  }
  const strict = build(crate);
  write(original);
  if (strict.ok) return { split: 0, back: [] };
  const goals = goalLines(strict.output);
  let total = 0;
  const next: Files = new Map();
  for (const [f, t] of original) {
    const from = maps.get(f) ?? [];
    const faulted = new Set<number>();
    for (const n of goals.get(f) ?? []) { const o = from[n - 1]; if (o !== null && o !== undefined) faulted.add(o); }
    const { text, split } = splitText(t, faulted);
    const why = split ? unsafeRewrite(t, text) : null;
    if (why) { console.error(`${f}: ${why}; left as it was`); next.set(f, t); continue; }
    next.set(f, text); total += split;
  }
  write(next);
  const back = new Set<string>();
  for (let round = 0; round < 12; round++) {
    const { ok, output } = build(crate);
    if (ok) return { split: total - back.size, back: [...back].sort() };
    const names = [...named(output)].filter((n) => !back.has(n));
    let gave = 0;
    for (const f of files) {
      let text = readFileSync(f, "utf8");
      for (const n of names) {
        const r = restoreFn(text, original.get(f) ?? "", n);
        if (r !== null && r !== text) { text = r; gave++; back.add(n); }
      }
      writeFileSync(f, text);
    }
    if (gave === 0) break;
  }
  write(original);
  console.error(`${crate.pkg}: the split doesn't build; restored`);
  return null;
}
