/**
 * Where a crate's proof time goes (#2304): the steps that AnTT spent on each generated answer, read from
 * the records that the crate's last `NAME.dev` run left in its cache.
 *
 *     bun tools/typescript/src/proof_steps.ts syntax                  totals, by goal kind, by tactic call, top goals
 *     bun tools/typescript/src/proof_steps.ts syntax --functions      also the costliest functions
 *     bun tools/typescript/src/proof_steps.ts syntax --top 40         more goals (default 15)
 *     bun tools/typescript/src/proof_steps.ts syntax --tsv            one line per goal: name, E, K, then each call
 *     bun tools/typescript/src/proof_steps.ts --state DIR             another `.dev` state (`RATTLE_DEV_STATE`)
 *
 * Run `bazel run //PACKAGE:NAME.dev` first, from a fresh state for a whole crate's figures: an unchanged
 * declaration keeps the record of the run that checked it, so after edits the figures mix runs.
 * (`RATTLE_DEV_STATE=DIR bazel run …` gives a fresh one.)
 *
 * Each record pack (`theorem.cache/records/*.decls.oantt`) holds, for each declaration, a JSON report:
 * `steps` (elaboration E, kernel K) and `calls`, each tactic call's name, steps and whether it proved
 * the goal. Steps don't depend on the machine or its load, unlike seconds. The default tactic calls
 * `grind_qf`, then `grind` with `default_tactic`; a failed `grind_qf` that costs about 4,000,000 steps
 * (its search budget) is the sign that it unfolded a definition it can't use, as `run` was in
 * syntax (strategies/choose-what-unfolds.md).
 */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { crateDir } from "../lib/crate_dirs.ts";
import { ROOT } from "../lib/toolkit.ts";

export type Call = { tactic: string; steps: number; proved: boolean };
export type Report = { name: string; e: number; k: number; calls: Call[]; pack: string };

/** The end (one past the closing brace) of the JSON object that starts at `start`, or -1. */
export function objectEnd(text: string, start: number): number {
  let depth = 0;
  let inString = false;
  for (let i = start; i < text.length; i++) {
    const c = text[i];
    if (inString) {
      if (c === "\\") i++;
      else if (c === '"') inString = false;
    } else if (c === '"') inString = true;
    else if (c === "{" || c === "[") depth++;
    else if (c === "}" || c === "]") {
      depth--;
      if (depth === 0) return i + 1;
    }
  }
  return -1;
}

/** The declarations' reports in one record pack's bytes, read as UTF-8. */
export function reports(text: string, pack = ""): Report[] {
  const found: Report[] = [];
  for (let at = text.indexOf('{"aux":'); at >= 0; at = text.indexOf('{"aux":', at + 1)) {
    const end = objectEnd(text, at);
    if (end < 0) break;
    let it: { name?: unknown; steps?: unknown; calls?: unknown };
    try {
      it = JSON.parse(text.slice(at, end));
    } catch {
      continue;
    }
    if (typeof it.name !== "string" || !Array.isArray(it.steps)) continue;
    const calls = (Array.isArray(it.calls) ? it.calls : []).map((c: unknown[]) => ({
      tactic: String(c[0]),
      steps: Number(c[2]),
      proved: c[3] === true,
    }));
    found.push({ name: it.name, e: Number(it.steps[0]), k: Number(it.steps[1]), calls, pack });
  }
  return found;
}

/** The generated answers' reports in a `.dev` state (the packs of `Rattle-CRATE-crate-answers`), and how
 * many goals have more than one record: a state that edits have reused mixes runs. */
export function answers(state: string): { all: Report[]; repeated: number } {
  const dir = join(state, "theorem.cache", "records");
  if (!existsSync(dir)) throw new Error(`no records in ${dir}: run the crate's .dev first`);
  const all: Report[] = [];
  for (const pack of readdirSync(dir).sort()) {
    if (!/-crate-answers(\.piece'\d+)?\.decls\.oantt$/.test(pack)) continue;
    all.push(...reports(readFileSync(join(dir, pack)).toString("utf8"), pack));
  }
  return { all, repeated: all.length - new Set(all.map((r) => r.name)).size };
}

/** The function a goal is about, from the crate's `mod-fn` names, longest first; else the first two parts. */
export function functionOf(goal: string, functions: string[]): string {
  for (const f of functions) if (goal.startsWith(f + "-")) return f;
  return goal.split("-").slice(0, 2).join("-");
}

/** A goal's kind: `returns`, `returns-clause-NAME`, `requires` (a call's), or what follows the function. */
export function kindOf(goal: string, fn: string): string {
  const rest = goal.slice(fn.length + 1);
  if (rest.startsWith("returns")) {
    const clause = rest.match(/-clause-([^-]+)/);
    return clause ? `returns-clause-${clause[1]}` : "returns";
  }
  if (/(^|-)requires(-|$)/.test(rest)) return "requires";
  const parts = rest.split("-");
  return parts.length > 1 ? `loop or step: ${parts[parts.length - 1]}` : rest;
}

/** The crate's functions as goals name them, `module-fn` (a root module's have no prefix), longest first. */
export function functionsOf(crate: string): string[] {
  const src = join(crateDir(crate), "src");
  const names = new Set<string>();
  for (const file of readdirSync(src, { recursive: true, encoding: "utf8" })) {
    if (!file.endsWith(".rt")) continue;
    const module = file.replace(/\.rt$/, "").replace(/\/mod$/, "").replaceAll("/", "-");
    const prefix = module === "lib" || module === "main" ? "" : module + "-";
    for (const m of readFileSync(join(src, file), "utf8").matchAll(/\bfn\s+([A-Za-z_][A-Za-z0-9_]*)/g)) names.add(prefix + m[1]);
  }
  return [...names].sort((a, b) => b.length - a.length);
}

const M = (n: number) => `${(n / 1e6).toFixed(1)} M`;

function table(rows: [string, number, number][], head: string): string[] {
  const out = [`| ${head} | Goals | Steps |`, "|---|---|---|"];
  for (const [key, count, steps] of rows) out.push(`| ${key} | ${count} | ${M(steps)} |`);
  return out;
}

function grouped(all: Report[], key: (r: Report) => string): [string, number, number][] {
  const by = new Map<string, [number, number]>();
  for (const r of all) {
    const k = key(r);
    const [c, s] = by.get(k) ?? [0, 0];
    by.set(k, [c + 1, s + r.e + r.k]);
  }
  return [...by].map(([k, [c, s]]) => [k, c, s] as [string, number, number]).sort((a, b) => b[2] - a[2]);
}

/** The report, as Markdown, ready for an issue. */
export function summary(all: Report[], functions: string[], top: number, byFunction: boolean): string[] {
  const total = all.reduce((n, r) => n + r.e + r.k, 0);
  const out = [`${all.length} answers, ${M(total)} steps (E ${M(all.reduce((n, r) => n + r.e, 0))}, K ${M(all.reduce((n, r) => n + r.k, 0))})`, ""];
  out.push(...table(grouped(all, (r) => kindOf(r.name, functionOf(r.name, functions))).slice(0, 12), "Goal kind"), "");
  const calls = new Map<string, [number, number]>();
  for (const r of all)
    for (const c of r.calls) {
      const k = `\`${c.tactic}\`, ${c.proved ? "proved" : "failed"}`;
      const [n, s] = calls.get(k) ?? [0, 0];
      calls.set(k, [n + 1, s + c.steps]);
    }
  out.push("| Tactic call | Calls | Steps |", "|---|---|---|");
  for (const [k, [n, s]] of [...calls].sort((a, b) => b[1][1] - a[1][1])) out.push(`| ${k} | ${n} | ${M(s)} |`);
  out.push("");
  if (byFunction) out.push(...table(grouped(all, (r) => functionOf(r.name, functions)).slice(0, top), "Function"), "");
  out.push("| Goal | Steps | Calls |", "|---|---|---|");
  for (const r of [...all].sort((a, b) => b.e + b.k - (a.e + a.k)).slice(0, top)) {
    const calls = r.calls.map((c) => `${c.tactic} ${c.proved ? "✓" : "✗"} ${M(c.steps)}`).join(", ");
    out.push(`| \`${r.name}\` | ${M(r.e + r.k)} | ${calls} |`);
  }
  return out;
}

function main(argv: string[]): number {
  let state = "";
  let crate = "";
  let top = 15;
  let tsv = false;
  let byFunction = false;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (a === "--state") state = argv[++i] ?? "";
    else if (a === "--top") top = Number(argv[++i]);
    else if (a === "--tsv") tsv = true;
    else if (a === "--functions") byFunction = true;
    else if (a === "-h" || a === "--help") {
      console.log("usage: proof_steps.ts CRATE [--functions] [--top N] [--tsv] [--state DIR]");
      return 0;
    } else crate = a;
  }
  if (!crate && !state) {
    console.error("usage: proof_steps.ts CRATE [--functions] [--top N] [--tsv] [--state DIR]");
    return 2;
  }
  if (!state) {
    const pkg = crateDir(crate).slice(ROOT.length + 1);
    state = join(ROOT, "bazel-bin", pkg, `${crate}.dev.state`);
  }
  let all: Report[];
  try {
    const found = answers(state);
    all = found.all;
    if (found.repeated > 0)
      console.error(`warning: ${found.repeated} goals have more than one record, from runs before an edit; ` +
        "for one run's figures, rerun .dev with a fresh RATTLE_DEV_STATE and pass it as --state");
  } catch (e) {
    console.error(`error: ${(e as Error).message}`);
    return 1;
  }
  if (tsv) {
    for (const r of all) console.log([r.name, r.e, r.k, ...r.calls.map((c) => `${c.tactic}:${c.proved ? 1 : 0}:${c.steps}`)].join("\t"));
    return 0;
  }
  console.log(summary(all, crate ? functionsOf(crate) : [], top, byFunction).join("\n"));
  return 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
