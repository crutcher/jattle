#!/usr/bin/env bun
/**
 * Julia's own tests as a conformance corpus (#2551), long before Verne can run `Test`: each `@test ex`
 * of a test file becomes a small program that prints `repr(ex)` after the setup it needs, each
 * `@test_throws T ex` one that ends with `ex`'s error (`lib/julia_tests.ts` says how the setup is
 * picked). What a program should give is what the reference Julia gives when it runs it, never the
 * test's own claim.
 *
 *     bun tools/typescript/src/julia_tests.ts survey [--files] [PATH...]
 *                                                                  what the tests need, counted, per group (per
 *                                                                  file, --files); by default every file of
 *                                                                  test/ and stdlib/NAME/test that holds a test
 *     bun tools/typescript/src/julia_tests.ts run [PATH...]        extract, run on Julia and on Verne, and tally
 *                                                                  agree / differ / refused; by default the
 *                                                                  files of tests/conformance/julia_tests/files.txt
 *     bun tools/typescript/src/julia_tests.ts run --update [PATH...]
 *                                                                  the same, then adds each program that agrees
 *                                                                  to the expected-pass set (passing.txt)
 *     bun tools/typescript/src/julia_tests.ts check                every program of the expected-pass set must
 *                                                                  still be extracted the same and agree, and
 *                                                                  every known difference must still differ
 *
 * PATH is a file of the Julia tree, `test/int.jl`. The tree is the reference Julia's at the commit that
 * `tests/conformance/julia_tests/files.txt` pins, read from the clone at `JULIA_SRC` (default
 * `~/git/julia`) by `git archive` into `build/julia_tests/src/COMMIT`: the clone's checkout is never
 * touched. Programs are written to `build/julia_tests/programs/`, and the last run's report, a row a
 * program (id, verdict, hash, detail), to `build/julia_tests/report.tsv`. Julia's runs are remembered
 * in the reuse store (`lib/reuse.ts`'s `storeDir()`, under `julia-tests/`), keyed by the program's
 * bytes and which Julia ran it. Verne is the built binary: `bazel build //crates/verne/cli/verne` first.
 * Each program runs on Verne twice, as `binary_check.ts` runs the conformance programs (#1566): by the
 * default evaluator (the recursion) and with `--machine`; it agrees only if both agree with Julia, and a
 * verdict that only the machine gives says `[--machine]`.
 *
 * The expected-pass set, `tests/conformance/julia_tests/passing.txt`, only grows: `check` fails for a
 * program in it that no longer agrees, that is no longer extracted, or that the extractor now writes
 * otherwise (its hash), and `run` names the programs outside it that agree, which `run --update` adds.
 * A program leaves the set only by hand, with the reason in the commit.
 *
 * Known differences, `tests/conformance/julia_tests/known_differences.txt` (`ID # why, #ISSUE`), are
 * programs on which Verne is known to differ from Julia, each for a filed bug. A run counts them as
 * `known`, not `differ`; `check` runs them too, and fails for one that no longer differs, which then
 * leaves the list (and `run --update` adds it to the set if it agrees).
 *
 * Exits 0; 1 for a failed check; 2 for a usage error or a missing tool.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { cratePath } from "../lib/crate_dirs.ts";
import { extract, type Extracted, type FileShape, NEEDS, SKIPS } from "../lib/julia_tests.ts";
import { juliaIdentity, storeDir } from "../lib/reuse.ts";
import { byCodePoint, Exit, juliaCommand, referenceJulia, requireReferenceJulia, ROOT } from "../lib/toolkit.ts";
import { agree, normalize } from "./compare.ts";

export const DIR = join(ROOT, "tests", "conformance", "julia_tests");
const BUILD = join(ROOT, "build", "julia_tests");
const READER = join(ROOT, "tools", "julia", "julia_tests_read.jl");
const BINARY = join(ROOT, "bazel-bin", cratePath("cli"), "verne", "verne");
/** Programs run at once: four Julias are about 1 GB. */
const JOBS = 4;

/** `files.txt`: the pinned commit (`commit SHA`), then the corpus's files, one a line; `#` starts a comment. */
export function parseFiles(text: string): { commit: string; files: string[] } {
  let commit = "";
  const files: string[] = [];
  for (const raw of text.split("\n")) {
    const line = raw.replace(/#.*/, "").trim();
    if (line === "") continue;
    const m = /^commit\s+([0-9a-f]{40})$/.exec(line);
    if (m) commit = m[1] ?? "";
    else files.push(line);
  }
  if (commit === "") throw new Exit("error: files.txt pins no commit (`commit SHA`)", 2);
  return { commit, files };
}

/** `passing.txt`: each program's id and its text's hash, a tab between, one a line; `#` lines are comments. */
export function parsePassing(text: string): Map<string, string> {
  const out = new Map<string, string>();
  for (const line of text.split("\n")) {
    if (line.trim() === "" || line.startsWith("#")) continue;
    const [id = "", hash = ""] = line.split("\t");
    out.set(id, hash);
  }
  return out;
}

/** `passing.txt`'s text: its header, then the set sorted by id. */
export function formatPassing(set: Map<string, string>): string {
  const head =
    "# The expected-pass set of Julia's own tests (#2551): each program must agree with the reference Julia.\n" +
    "# `bun tools/typescript/src/julia_tests.ts run --update` adds programs; one leaves only by hand. ID<TAB>HASH.\n";
  return head + [...set].sort(([a], [b]) => byCodePoint(a, b)).map(([id, h]) => `${id}\t${h}\n`).join("");
}

/**
 * `known_differences.txt`: an id a line, then `#` and why it differs, which must cite the issue filed
 * for it (`#N`); blank lines and lines that start with `#` are comments.
 */
export function parseKnown(text: string): Map<string, string> {
  const out = new Map<string, string>();
  for (const raw of text.split("\n")) {
    const line = raw.trim();
    if (line === "" || line.startsWith("#")) continue;
    const at = line.indexOf(" #");
    const id = (at < 0 ? line : line.slice(0, at)).trim();
    const why = at < 0 ? "" : line.slice(at + 2).trim();
    if (!/#\d+/.test(why)) throw new Exit(`error: known_differences.txt: ${id} cites no issue (\`ID # why, #N\`)`, 2);
    out.set(id, why);
  }
  return out;
}

/** A program's hash, as `passing.txt` records it: its text's SHA-256, the first 16 digits. */
export const programHash = (program: string) => createHash("sha256").update(program).digest("hex").slice(0, 16);

/** The Julia tree at `commit`, exported once. */
function tree(commit: string): string {
  const at = join(BUILD, "src", commit);
  if (existsSync(join(at, ".done"))) return at;
  const clone = process.env.JULIA_SRC ?? join(homedir(), "git", "julia");
  mkdirSync(at, { recursive: true });
  const archive = Bun.spawnSync(["sh", "-c", 'git -C "$0" archive "$1" test stdlib | tar -x -C "$2"', clone, commit, at]);
  if (archive.exitCode !== 0) throw new Exit(`error: can't export ${commit} from ${clone} (JULIA_SRC): ${archive.stderr}`, 2);
  writeFileSync(join(at, ".done"), "");
  return at;
}

/** Every test file of the tree: `test/**.jl` and `stdlib/NAME/test/**.jl` that hold a `@test`. */
function allTestFiles(root: string): string[] {
  const out: string[] = [];
  const walk = (rel: string) => {
    for (const e of readdirSync(join(root, rel), { withFileTypes: true })) {
      const p = `${rel}/${e.name}`;
      if (e.isDirectory()) walk(p);
      else if (p.endsWith(".jl") && (p.startsWith("test/") || /^stdlib\/[^/]+\/test\//.test(p)) && readFileSync(join(root, p), "utf8").includes("@test"))
        out.push(p);
    }
  };
  walk("test");
  walk("stdlib");
  return out.sort(byCodePoint);
}

/** The files' shapes, by the reader in the reference Julia. */
function shapes(root: string, files: string[]): FileShape[] {
  const [cmd = "", ...args] = juliaCommand(READER, root, ...files);
  const done = Bun.spawnSync([cmd, ...args], { cwd: ROOT, stdout: "pipe", stderr: "pipe" });
  if (done.exitCode !== 0) throw new Exit(`error: julia_tests_read.jl failed:\n${done.stderr}`, 2);
  return done.stdout
    .toString()
    .split("\n")
    .filter((l) => l !== "")
    .map((l) => JSON.parse(l) as FileShape);
}

function extractAll(commit: string, files: string[]): Extracted[] {
  const root = tree(commit);
  const source = `Julia ${referenceJulia()} (${commit.slice(0, 10)})`;
  return shapes(root, files).flatMap((s) => (s.error !== undefined ? [] : extract(s, readFileSync(join(root, s.path)), source)));
}

// ---- survey

/**
 * The survey's table: per group (Base's `test/`, each stdlib package, the totals; or each file, `byFile`),
 * the tests by kind, need and skip.
 */
export function survey(all: Extracted[], byFile = false): string {
  const groups = new Map<string, Map<string, number>>();
  const add = (g: string, col: string) => {
    const m = groups.get(g) ?? new Map<string, number>();
    m.set(col, (m.get(col) ?? 0) + 1);
    groups.set(g, m);
  };
  for (const x of all) {
    const std = x.path.startsWith("stdlib/");
    for (const g of [byFile ? x.path : std ? `stdlib/${x.path.split("/")[1]}` : "test", std ? "= stdlib" : "= Base", "= all"]) {
      add(g, x.need ?? x.skip ?? "?");
      add(g, `kind:${x.kind}`);
    }
  }
  const kinds = ["test", "throws", "broken", "skip", "other_test"];
  const cols = [...NEEDS, ...SKIPS];
  const lines = [["group", ...kinds.map((k) => `@${k}`), ...cols.map((c) => (SKIPS.includes(c as (typeof SKIPS)[number]) ? `skip:${c}` : c))].join("\t")];
  for (const [g, m] of [...groups].sort(([a], [b]) => byCodePoint(a, b))) {
    lines.push([g, ...kinds.map((k) => String(m.get(`kind:${k}`) ?? 0)), ...cols.map((c) => String(m.get(c) ?? 0))].join("\t"));
  }
  return `${lines.join("\n")}\n`;
}

// ---- run

/** How a run ended and what it printed: the status line (`ok`, or its error's first line), and stdout. */
export interface Outcome {
  status: string;
  stdout: string;
  timedOut: boolean;
}

/** A run's status line, as `regenerate.sh` reads Julia's: `ok`, or the error's first line, less `ERROR: LoadError: `. */
export function statusOf(exit: number | null, stderr: string): string {
  if (exit === 0) return "ok";
  for (const line of stderr.split("\n")) {
    const m = /^ERROR: (?:LoadError: )?(.*)$/.exec(line);
    if (m) return m[1] ?? "";
  }
  return `exit ${exit}`;
}

async function runOne(cmd: string[], file: string, seconds: number): Promise<Outcome> {
  const p = Bun.spawn([...cmd, file], { cwd: BUILD, stdout: "pipe", stderr: "pipe", stdin: "ignore" });
  let timedOut = false;
  const timer = setTimeout(() => {
    timedOut = true;
    p.kill(9);
  }, seconds * 1000);
  const [stdout, stderr] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  const exit = await p.exited;
  clearTimeout(timer);
  return { status: timedOut ? "timeout" : statusOf(exit, stderr), stdout, timedOut };
}

/** `f` over `items`, at most `jobs` at once, the results in `items`' order. */
async function pool<T, R>(items: T[], jobs: number, f: (t: T) => Promise<R>): Promise<R[]> {
  const out: R[] = new Array<R>(items.length);
  let next = 0;
  await Promise.all(
    Array.from({ length: Math.min(jobs, items.length) }, async () => {
      while (next < items.length) {
        const i = next++;
        out[i] = await f(items[i] as T);
      }
    }),
  );
  return out;
}

/** A program's verdict. `julia_error` and `no_throw` are the extractor's failures: Julia didn't do what the test did. */
export interface Verdict {
  id: string;
  verdict: "agree" | "differ" | "known" | "refused" | "julia_error" | "no_throw" | "timeout" | "skipped";
  detail: string;
  hash: string;
}

const fileName = (id: string) => `${id.replace(/[/:#]/g, "_")}.jl`;
/** An outcome as compare.ts reads output: bytes in a `latin1` string, the program's path written `FILE`. */
const shown = (o: Outcome, path: string) =>
  normalize(Buffer.from(`${o.status}\n${o.stdout}`, "utf8").toString("latin1"), ["paths"], { path, home: homedir() });

/** Whether Verne's outcome agrees with Julia's, for a program of kind `kind` (`test` or `throws`). */
export function judge(kind: string, julia: Outcome, verne: Outcome, path: string): Omit<Verdict, "id" | "hash"> {
  if (julia.timedOut) return { verdict: "julia_error", detail: "timeout" };
  if (kind === "test" && julia.status !== "ok") return { verdict: "julia_error", detail: julia.status };
  if (kind === "throws" && julia.status === "ok") return { verdict: "no_throw", detail: "" };
  if (verne.timedOut) return { verdict: "timeout", detail: "" };
  const refusal = /not supported by verne yet:? ?(.*)$/.exec(verne.status);
  if (refusal) return { verdict: "refused", detail: refusal[1] || "(unnamed)" };
  const why = agree(shown(julia, path), shown(verne, path), ["float"], path, []);
  return why === null ? { verdict: "agree", detail: "" } : { verdict: "differ", detail: `${verne.status} | ${why.split("\n")[0]}` };
}

type Judged = Omit<Verdict, "id" | "hash">;

/**
 * One verdict from the two evaluators' (#1566): the recursion's, unless it agrees and the machine's
 * doesn't, which then stands, marked `[--machine]`. (The machine is run only when the recursion agrees.)
 */
export function bothPasses(recursion: Judged, machine: Judged): Judged {
  if (recursion.verdict !== "agree" || machine.verdict === "agree") return recursion;
  return { ...machine, detail: `[--machine] ${machine.detail}` };
}

/** A verdict with the known differences applied: a listed program that differs is `known`, with why. */
export function withKnown(v: Judged, why: string | undefined): Judged {
  return why !== undefined && v.verdict === "differ" ? { verdict: "known", detail: `${why} | ${v.detail}` } : v;
}

async function runAll(all: Extracted[], known: Map<string, string>): Promise<Verdict[]> {
  requireReferenceJulia();
  if (!existsSync(BINARY)) throw new Exit(`error: no ${BINARY}: bazel build //crates/verne/cli/verne`, 2);
  const programs = join(BUILD, "programs");
  mkdirSync(programs, { recursive: true });
  const julia = juliaCommand();
  const identity = juliaIdentity(julia);
  const cache = join(storeDir(), "julia-tests");
  mkdirSync(cache, { recursive: true });
  return pool(all, JOBS, async (x): Promise<Verdict> => {
    if (x.program === undefined) return { id: x.id, verdict: "skipped", detail: x.skip ?? "", hash: "" };
    const hash = programHash(x.program);
    const path = join(programs, fileName(x.id));
    writeFileSync(path, x.program);
    const key = createHash("sha256").update(identity).update("\0").update(x.program).digest("hex");
    const kept = join(cache, `${key}.json`);
    let expected: Outcome;
    if (existsSync(kept)) expected = JSON.parse(readFileSync(kept, "utf8")) as Outcome;
    else {
      expected = await runOne(julia, path, 300);
      if (!expected.timedOut) writeFileSync(kept, JSON.stringify(expected));
    }
    const recursion = judge(x.kind, expected, await runOne([BINARY], path, 60), path);
    const machine = recursion.verdict === "agree" ? judge(x.kind, expected, await runOne([BINARY, "--machine"], path, 60), path) : recursion;
    return { id: x.id, hash, ...withKnown(bothPasses(recursion, machine), known.get(x.id)) };
  });
}

/** The tally: each verdict's count, then the refusals and the skips by reason, most first. */
export function tally(vs: Verdict[]): string {
  const count = (xs: string[]) => {
    const m = new Map<string, number>();
    for (const x of xs) m.set(x, (m.get(x) ?? 0) + 1);
    return [...m].sort((a, b) => b[1] - a[1] || byCodePoint(a[0], b[0]));
  };
  const lines = count(vs.map((v) => v.verdict)).map(([v, n]) => `${v}\t${n}`);
  const refusals = count(vs.filter((v) => v.verdict === "refused").map((v) => v.detail));
  if (refusals.length > 0) lines.push("", "refused, by what Verne names:", ...refusals.map(([r, n]) => `  ${n}\t${r}`));
  const skips = count(vs.filter((v) => v.verdict === "skipped").map((v) => v.detail));
  if (skips.length > 0) lines.push("", "not extracted, by why:", ...skips.map(([r, n]) => `  ${n}\t${r}`));
  return `${lines.join("\n")}\n`;
}

/**
 * What a run means for the expected-pass set and the known differences: the set's programs that fail
 * (no longer agree, or are written otherwise), the programs of either that the files no longer give,
 * those outside the set that agree, and the known differences that no longer differ.
 */
export function ratchet(
  passing: Map<string, string>,
  files: string[],
  vs: Verdict[],
  known: Map<string, string> = new Map(),
): { bad: Verdict[]; missing: string[]; fresh: Verdict[]; stale: Verdict[] } {
  const ran = new Set(vs.map((v) => v.id));
  const bad = vs.filter((v) => passing.has(v.id) && (v.verdict !== "agree" || passing.get(v.id) !== v.hash));
  const inFiles = (id: string) => files.includes(id.split(":")[0] ?? "");
  const missing = [...new Set([...passing.keys(), ...known.keys()])].filter((id) => inFiles(id) && !ran.has(id)).sort(byCodePoint);
  const fresh = vs.filter((v) => v.verdict === "agree" && !passing.has(v.id));
  const stale = vs.filter((v) => known.has(v.id) && v.verdict !== "known");
  return { bad, missing, fresh, stale };
}

export async function main(argv: string[]): Promise<number> {
  try {
    const [command = "", ...rest] = argv;
    const update = rest.includes("--update");
    const byFile = rest.includes("--files");
    const paths = rest.filter((a) => a !== "--update" && a !== "--files");
    const { commit, files } = parseFiles(readFileSync(join(DIR, "files.txt"), "utf8"));
    const passingPath = join(DIR, "passing.txt");
    const passing = parsePassing(existsSync(passingPath) ? readFileSync(passingPath, "utf8") : "");
    const knownPath = join(DIR, "known_differences.txt");
    const known = parseKnown(existsSync(knownPath) ? readFileSync(knownPath, "utf8") : "");
    for (const id of known.keys()) if (passing.has(id)) throw new Exit(`error: ${id} is both in passing.txt and a known difference`, 2);
    if (command === "survey") {
      console.log(survey(extractAll(commit, paths.length > 0 ? paths : allTestFiles(tree(commit))), byFile).trimEnd());
      return 0;
    }
    if (command !== "run" && command !== "check") throw new Exit("usage: julia_tests.ts survey [--files] [PATH...] | run [--update] [PATH...] | check", 2);
    const checked = (id: string) => passing.has(id) || known.has(id);
    const chosen =
      command === "check" ? [...new Set([...passing.keys(), ...known.keys()].map((id) => id.split(":")[0] ?? ""))].sort(byCodePoint) : paths.length > 0 ? paths : files;
    const all = extractAll(commit, chosen);
    const vs = await runAll(command === "check" ? all.filter((x) => checked(x.id)) : all, known);
    mkdirSync(BUILD, { recursive: true });
    writeFileSync(join(BUILD, "report.tsv"), vs.map((v) => `${v.id}\t${v.verdict}\t${v.hash}\t${v.detail}\n`).join(""));
    console.log(tally(vs).trimEnd());
    const { bad, missing, fresh, stale } = ratchet(passing, chosen, vs, known);
    if (update) {
      for (const v of fresh) passing.set(v.id, v.hash);
      writeFileSync(passingPath, formatPassing(passing));
      console.log(`\nexpected-pass set: ${fresh.length} added, ${passing.size} in all`);
    } else if (fresh.length > 0) {
      console.log(`\n${fresh.length} programs agree outside the expected-pass set: \`run --update\` adds them`);
    }
    for (const v of bad) console.log(`FAIL ${v.id}: ${v.verdict === "agree" ? "extracted otherwise (its hash changed)" : `${v.verdict}: ${v.detail}`}`);
    for (const id of missing) console.log(`FAIL ${id}: no longer extracted`);
    for (const v of stale) console.log(`FAIL ${v.id}: a known difference that is now ${v.verdict}: take it off known_differences.txt`);
    return bad.length + missing.length + stale.length > 0 ? 1 : 0;
  } catch (e) {
    if (e instanceof Exit) {
      console.error(e.message);
      return e.status;
    }
    throw e;
  }
}

if (import.meta.main) process.exit(await main(process.argv.slice(2)));
