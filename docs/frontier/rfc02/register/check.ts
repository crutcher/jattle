#!/usr/bin/env bun
// Checks the register, and answers simple questions about it.
//   bun docs/frontier/rfc02/register/check.ts               ids, statuses and evidence; fails if a row is broken
//   bun docs/frontier/rfc02/register/check.ts --issues      also asks GitHub (needs `gh`) which linked issues and pull requests have closed
//   bun docs/frontier/rfc02/register/check.ts --list open   the rows with that status, one a line
// A row is a line of a table whose first cell is an id: a letter for the kind, and a number that is never used twice.
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const KINDS: Record<string, { what: string; statuses: string[] }> = {
  C: { what: "claim", statuses: ["proved", "ran", "measured", "refuted", "stale"] },
  F: { what: "finding", statuses: ["open", "filed", "fixed", "suspected", "dropped"] },
  B: { what: "blocker", statuses: ["open", "cleared"] },
  Q: { what: "question", statuses: ["open", "answered", "parked"] },
  D: { what: "decision", statuses: ["open", "decided", "moot"] },
  A: { what: "assumption", statuses: ["holds", "shaken", "fell"] },
  L: { what: "lesson from Julia", statuses: ["holds"] },
  M: { what: "difference from main", statuses: ["open", "agreed", "landed", "undone"] },
};
const OVER = new Set(["fixed", "dropped", "cleared", "answered", "moot", "fell", "refuted", "landed", "undone"]);

type Row = { id: string; status: string; cells: string[]; at: string };
const rows: Row[] = [];
const faults: string[] = [];
const last = new Map<string, string>();
for (const file of readdirSync(import.meta.dir).filter((f) => f.endsWith(".md")).sort()) {
  readFileSync(join(import.meta.dir, file), "utf8").split("\n").forEach((line, i) => {
    const cells = line.split(/(?<!\\)\|/).slice(1, -1).map((c) => c.trim());
    const id = cells[0]?.replaceAll("*", "") ?? "";
    if (!/^[A-Z]\d+$/.test(id)) return;
    const at = `${file}:${i + 1}`;
    const kind = KINDS[id[0]!];
    const status = (cells[1] ?? "").split(/[ ,]/)[0]!;
    if (!kind) faults.push(`${at}: ${id} has no kind`);
    else if (!kind.statuses.includes(status)) faults.push(`${at}: ${id}, a ${kind.what}, can't be "${status}"; it is one of ${kind.statuses.join(", ")}`);
    if (last.has(id)) faults.push(`${at}: ${id} is also at ${last.get(id)}`);
    if (cells.length < 4 || cells.slice(2, 4).some((c) => c === "")) faults.push(`${at}: ${id} has an empty cell among its first four`);
    if (/\/home\/|\/Users\/|\/tmp\/|local_[0-9a-f]{8}/.test(line)) faults.push(`${at}: ${id} names a path or session of one machine`);
    last.set(id, at);
    rows.push({ id, status, cells, at });
  });
}
const want = process.argv.indexOf("--list");
if (want > 0) for (const r of rows.filter((r) => r.status === process.argv[want + 1])) console.log(`${r.id}\t${r.cells[2]}`);
if (process.argv.includes("--issues")) {
  const cited = new Map<number, Row[]>();
  for (const r of rows) for (const m of r.cells.join(" ").matchAll(/crutcher\/verne(?:#|\/issues\/|\/pull\/)(\d+)/g)) {
    const n = Number(m[1]);
    cited.set(n, [...(cited.get(n) ?? []), r]);
  }
  await Promise.all([...cited].map(async ([n, by]) => {
    const p = Bun.spawn(["gh", "api", `repos/crutcher/verne/issues/${n}`, "--jq", '.state + " " + .title'], { stdout: "pipe", stderr: "ignore" });
    const text = (await new Response(p.stdout).text()).trim();
    if ((await p.exited) !== 0) return void faults.push(`#${n}: GitHub didn't answer`);
    const live = by.filter((r) => !OVER.has(r.status)).map((r) => `${r.id} (${r.status})`);
    if (text.startsWith("closed") && live.length) console.log(`#${n} is closed, see ${live.join(", ")}: ${text.slice(7, 100)}`);
  }));
}
const count = new Map<string, number>();
for (const r of rows) count.set(`${KINDS[r.id[0]!]?.what ?? "?"} ${r.status}`, (count.get(`${KINDS[r.id[0]!]?.what ?? "?"} ${r.status}`) ?? 0) + 1);
if (want < 0) console.log([...count].sort().map(([k, n]) => `${n} ${k}`).join("; "));
for (const f of faults) console.error(f);
process.exit(faults.length ? 1 : 0);
