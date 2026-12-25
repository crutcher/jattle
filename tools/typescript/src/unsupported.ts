#!/usr/bin/env bun
/**
 * What `tests/conformance/unsupported/` measures (#1784): each program there is a gap, and its header
 * names the open issue whose work would lift it, on a line of its own:
 *
 *     # Lifted by: #1104
 *
 * (several issues, or an epic, are allowed: `# Lifted by: #29, #1637`). When every issue a program cites
 * has closed, the gap should have closed too: the program runs, and belongs in `run/`, with Julia's output
 * expected; or the citation is stale, and should name the issue that is still open.
 *
 *     bun tools/typescript/src/unsupported.ts           the tally: each cited issue, its state, its programs
 *     bun tools/typescript/src/unsupported.ts --check   every program cites an issue and has its `.refused`
 *                                                       (offline); every cited issue is open (on GitHub)
 *
 * `--check` exits 1 for a missing citation, a missing `.refused`, or a program all of whose issues closed;
 * 2 if the offline checks pass but GitHub can't be asked, as `schedule.py check` does (presubmit warns).
 */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { ROOT } from "../lib/toolkit.ts";

export const DIR = "tests/conformance/unsupported";

const MARK = /^#\s*Lifted by:\s*(.*)$/m;

/** The issues a program's header cites as lifting it, in order; null if it has no `Lifted by:` line. */
export function liftedBy(text: string): number[] | null {
  const m = MARK.exec(text);
  if (!m) return null;
  return [...(m[1] ?? "").matchAll(/#(\d+)/g)].map((x) => Number(x[1]));
}

/** The programs, by file name, each with the issues it cites (null: none cited). */
export function programs(dir: string = join(ROOT, DIR)): Map<string, number[] | null> {
  const out = new Map<string, number[] | null>();
  for (const f of readdirSync(dir).filter((f) => f.endsWith(".jl")).sort()) {
    out.set(f, liftedBy(readFileSync(join(dir, f), "utf8")));
  }
  return out;
}

/** Each cited issue's programs, the issues in ascending order. */
export function tally(ps: Map<string, number[] | null>): Map<number, string[]> {
  const t = new Map<number, string[]>();
  for (const [f, ns] of ps) for (const n of ns ?? []) t.set(n, [...(t.get(n) ?? []), f]);
  return new Map([...t].sort((a, b) => a[0] - b[0]));
}

/** Programs whose issues have all closed, given each issue's state (`OPEN` or `CLOSED`). */
export function stale(ps: Map<string, number[] | null>, state: Map<number, string>): [string, number[]][] {
  const out: [string, number[]][] = [];
  for (const [f, ns] of ps) {
    if (ns && ns.length > 0 && ns.every((n) => state.get(n) === "CLOSED")) out.push([f, ns]);
  }
  return out;
}

/** The issues' states from GitHub, in one GraphQL query; null if GitHub can't be asked. */
export function states(issues: number[]): Map<number, string> | null {
  if (issues.length === 0) return new Map();
  const repo = spawnSync("gh", ["repo", "view", "--json", "owner,name", "--jq", ".owner.login + \" \" + .name"], { cwd: ROOT, encoding: "utf8" });
  if (repo.status !== 0) return null;
  const [owner, name] = repo.stdout.trim().split(" ");
  const fields = issues.map((n) => `i${n}: issueOrPullRequest(number: ${n}) { ... on Issue { state } ... on PullRequest { state } }`).join(" ");
  const q = `query { repository(owner: "${owner}", name: "${name}") { ${fields} } }`;
  const r = spawnSync("gh", ["api", "graphql", "-f", `query=${q}`], { cwd: ROOT, encoding: "utf8" });
  if (r.status !== 0) return null;
  const data = JSON.parse(r.stdout)?.data?.repository ?? {};
  const out = new Map<number, string>();
  for (const n of issues) {
    const s = data[`i${n}`]?.state;
    if (typeof s === "string") out.set(n, s === "MERGED" ? "CLOSED" : s);
  }
  return out;
}

export function main(args: string[]): number {
  const ps = programs();
  const t = tally(ps);
  if (!args.includes("--check")) {
    const st = states([...t.keys()]);
    for (const [n, fs] of t) console.log(`#${n}\t${st?.get(n) ?? "?"}\t${fs.length}\t${fs.map((f) => f.replace(/\.jl$/, "")).join(" ")}`);
    const none = [...ps].filter(([, ns]) => !ns || ns.length === 0).map(([f]) => f);
    if (none.length > 0) console.log(`(none)\t-\t${none.length}\t${none.join(" ")}`);
    console.log(`${ps.size} programs, ${t.size} issues${st ? "" : " (states unknown: GitHub can't be asked)"}`);
    return 0;
  }
  let bad = 0;
  for (const [f, ns] of ps) {
    if (!ns || ns.length === 0) { console.log(`${DIR}/${f}: no \`# Lifted by: #N\` line naming the open issue that would lift it`); bad++; }
    if (!existsSync(join(ROOT, DIR, f.replace(/\.jl$/, ".refused")))) { console.log(`${DIR}/${f}: no .refused`); bad++; }
  }
  if (bad > 0) return 1;
  const st = states([...t.keys()]);
  if (st === null) { console.log("unsupported/: every program cites an issue; their states unchecked, since GitHub can't be asked"); return 2; }
  const gone = stale(ps, st);
  for (const [f, ns] of gone) {
    console.log(`${DIR}/${f}: ${ns.map((n) => `#${n}`).join(", ")} closed: if it runs, move it to run/ with Julia's output; else cite the open issue that would lift it`);
  }
  if (gone.length > 0) return 1;
  console.log(`${ps.size} unsupported programs, each lifted by an open issue (${t.size} issues)`);
  return 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
