#!/usr/bin/env bun
/**
 * A crate's law fixtures (#843; reworked from napes's `tools/python/law_fixtures.py`, #1035): uses of its
 * lemmas that AnTT must accept, and claims it must refuse, as files that stay.
 *
 *     bun tools/typescript/src/law_fixtures.ts [CRATE...]    every crate with a fixtures/ folder, by default
 *         --no-cache     check without AnTT's cache (build/laws-cache by default)
 *         --jobs N       AnTT's parallel jobs (4)
 *
 * Presubmit runs it as a stage, beside `tools/shell/spec_check.sh`, with the same `antt`: the one Rattle's
 * bootstrap built (`RATTLE`, or ../rattle beside this repository; `lib/antt.ts`'s `anttBinary`), and
 * AnTT's `lib/` beside it. There is no Bazel test and no repository rule for it. A crate's fixtures are
 * found by its folder, so a crate can't have fixtures that nothing runs.
 *
 * A fixture is one file, `fixtures/accept/NAME.antt` or `fixtures/reject/NAME.antt`, in the format of
 * AnTT's own (`antt/fixtures/README.md` in the Rattle checkout), with a `why` that is required. It opens
 * with a header:
 *
 *     -- expect: reject [TypeMismatch] claim      (or: -- expect: accept)
 *     -- also: [DependsOnUnadmitted] user         (each other declaration that is refused, with its kind)
 *     -- message: text                            (text that the first claim's errors must hold; optional)
 *     -- why: what makes the claim false, or what the use shows, on as many comment lines as it takes
 *
 * An accept fixture passes if every declaration is admitted. A reject fixture passes if just the
 * declarations that its header names are refused, each with that kind as its first error's. So it fails if
 * a claim is proved, if it is refused for another reason, and if a mistake elsewhere in the file is refused
 * too.
 *
 * The files are checked in a project of their own, in a temporary folder. The project mounts AnTT's `std`
 * and `native`, and the crate's `lemmas/` as `Rattle.CRATE.specs.Lemmas`. A fixture can't import a lemma
 * module that needs Rattle's core library or its prelude, which AnTT alone doesn't have.
 */
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, relative } from "node:path";
import { anttBinary, anttLib } from "../lib/antt.ts";
import { crateDirs } from "../lib/crate_dirs.ts";
import { isDir, ROOT, walk } from "../lib/toolkit.ts";

/** The folder of a crate that holds its fixtures, and its two sides. */
export const FIXTURES = "fixtures";
const SIDES = ["accept", "reject"] as const;
type Side = (typeof SIDES)[number];

const EXPECT = /^-- expect: (?:(accept)|reject \[(\w+)\] (\S+))$/su;
const ALSO = /^\[(\w+)\] (\S+)$/su;
/**
 * Kinds that say nothing against a claim (ElabErrorKind in AnTT's crates/antt-elab/src/elab/error.rs, and
 * the fixtures' HasHoles): text that wasn't read as meant, such as a misspelled name; a form that AnTT
 * doesn't take; a limit; a fault of AnTT's; and a goal left open.
 */
export const NO_REFUSAL = new Set(["Parse", "Layout", "NoModule", "Scope", "Unsupported", "NotYetSupported", "ResourceLimit", "Internal", "HasHoles"]);

export class HeaderError extends Error {}

export type Header = {
  expect: Side;
  /** Each declaration that must be refused, with its kind, in the header's order. */
  refused: Map<string, string>;
  /** The declaration of the first line. */
  claim: string | null;
  messages: string[];
  why: string;
};

/** Python's `str.strip()` of whitespace, for header values. */
const strip = (s: string) => s.replace(/^\s+|\s+$/gu, "");

/** The header of a fixture's text. Throws HeaderError if it isn't one, or gives no reason. */
export function parseHeader(text: string): Header {
  const lines = text.split("\n");
  const first = EXPECT.exec((lines[0] ?? "").trimEnd());
  if (!first) throw new HeaderError("line 1 isn't `-- expect: accept` or `-- expect: reject [Kind] name`");
  const [, accept, kind, name] = first;
  const header: Header = { expect: accept ? "accept" : "reject", refused: new Map(), claim: null, messages: [], why: "" };

  const refuse = (kind: string, name: string) => {
    if (NO_REFUSAL.has(kind)) throw new HeaderError(`[${kind}] doesn't refuse a claim, so no fixture can expect it`);
    if (header.refused.has(name)) throw new HeaderError(`the header names \`${name}\` twice`);
    header.refused.set(name, kind);
  };

  if (!accept) {
    header.claim = name as string;
    refuse(kind as string, name as string);
  }
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i] as string;
    const rest = line.startsWith("-- ") ? line.slice(3) : line;
    const colon = rest.indexOf(":");
    const key = colon < 0 ? rest : rest.slice(0, colon);
    const value = colon < 0 ? "" : strip(rest.slice(colon + 1));
    if (!line.startsWith("-- ") || !["also", "message", "why"].includes(key)) {
      throw new HeaderError(`line ${i + 1} should go on with the header, which has no \`-- why:\` yet`);
    }
    if (key === "why") {
      const reason = [value];
      for (const more of lines.slice(i + 1)) {
        if (!more.startsWith("--")) break;
        reason.push(strip(more.slice(2)));
      }
      header.why = strip(reason.join(" "));
      break;
    }
    if (accept) throw new HeaderError(`\`-- ${key}:\` is only for a reject fixture`);
    if (key === "message") {
      if (!value) throw new HeaderError("`-- message:` has no text");
      header.messages.push(value);
    } else {
      const also = ALSO.exec(value);
      if (!also) throw new HeaderError(`line ${i + 1} isn't \`-- also: [Kind] name\``);
      refuse(also[1] as string, also[2] as string);
    }
  }
  if (!header.why) throw new HeaderError("the header gives no reason: `-- why:` is required");
  return header;
}

/** What `antt report` says of a declaration, as far as this reads it. */
export type Declaration = { name: string; status: string; errors: { kind: string; summary?: string; message?: string; finding?: string }[]; obligations: unknown[] };
/** What `antt report` says of a module. */
export type Module = {
  name?: string;
  library?: string;
  stopped: { kind: string; message?: string } | null;
  declaration_reports: Declaration[];
  counts: { admitted: number; errors_outside: number };
  verdict: string;
};
export type Report = { modules: Module[]; caught: { what?: string }[] };

/** Every string in a JSON value. */
function* strings(value: unknown): Generator<string> {
  if (typeof value === "string") yield value;
  else if (Array.isArray(value)) for (const part of value) yield* strings(part);
  else if (value !== null && typeof value === "object") for (const part of Object.values(value)) yield* strings(part);
}

/** Text on one line, its runs of whitespace one space (Python's `" ".join(s.split())`). */
const oneLine = (s: string) => s.split(/\s+/u).filter(Boolean).join(" ");

/** The kind of a declaration's first error, by AnTT's own names, or null if it was admitted. */
export function refusal(d: Declaration): string | null {
  if (d.errors.length) return (d.errors[0] as { kind: string }).kind;
  const by: Record<string, string | null> = { admitted: null, unsolved: "Unsolved", "has-holes": "HasHoles" };
  return d.status in by ? (by[d.status] as string | null) : d.status;
}

/** What AnTT says first of a refused declaration, on one line. */
function said(d: Declaration): string {
  const e = d.errors[0];
  if (e === undefined) return "it left something undetermined";
  return oneLine(String(e.summary || e.message || e.finding)).slice(0, 400);
}

/** What is wrong with a fixture, given its module's entry in `antt report`: a list of lines, empty if it passes. */
export function judge(header: Header, module: Module): string[] {
  if (module.stopped) {
    const error = module.stopped;
    return [`AnTT stopped before the end of the file, so it judged no claim: [${error.kind}] ${error.message ?? "None"}`];
  }
  // The report of a project leaves out the declarations that were admitted. An entry with no name is a line
  // that declares nothing, such as a `use` line.
  const outside = module.declaration_reports.filter((d) => !d.name);
  const declarations = new Map(module.declaration_reports.filter((d) => d.name).map((d) => [d.name, d]));
  const wrong = outside.map((d) => `there is an error outside any declaration: [${refusal(d)}] ${said(d)}`);
  if (module.counts.errors_outside && !outside.length) wrong.push("there is an error outside any declaration");
  for (const [name, kind] of header.refused) {
    const d = declarations.get(name);
    const got = d ? refusal(d) : null;
    if (got === null) wrong.push(`\`${name}\` should be refused with [${kind}], and was admitted (or the file doesn't declare it)`);
    else if (got !== kind) wrong.push(`\`${name}\` should be refused with [${kind}], and was with [${got}]: ${said(d as Declaration)}`);
  }
  for (const [name, d] of declarations) {
    const got = refusal(d);
    if (got && !header.refused.has(name)) wrong.push(`\`${name}\` was refused with [${got}], which the header doesn't say: ${said(d)}`);
  }
  const told = header.claim === null ? undefined : declarations.get(header.claim);
  if (told) {
    const text = [...strings([told.errors, told.obligations])].map(oneLine);
    for (const message of header.messages) {
      if (!text.some((t) => t.includes(oneLine(message)))) wrong.push(`no error of \`${header.claim}\` says \`${message}\``);
    }
  }
  if (header.expect === "accept" && !wrong.length) {
    if (!module.counts.admitted) wrong.push("it declares nothing, so it shows nothing");
    else if (module.verdict !== "accepted") wrong.push(`AnTT's verdict is ${module.verdict}`);
  }
  return wrong;
}

export type Fixture = { side: Side; name: string; path: string };

/** Each fixture under a crate's `fixtures/`, and what is wrong with where files are. */
export function fixtures(folder: string): [Fixture[], string[]] {
  const found: Fixture[] = [];
  const wrong: string[] = [];
  for (const path of walk(folder, ".antt")) {
    const place = relative(folder, path);
    const parts = place.split("/");
    const stem = basename(path, ".antt");
    if (parts.length !== 2 || !(SIDES as readonly string[]).includes(parts[0] as string)) {
      wrong.push(`${FIXTURES}/${place}: a fixture is ${FIXTURES}/accept/NAME.antt or ${FIXTURES}/reject/NAME.antt`);
    } else if (!/^[A-Z][A-Za-z0-9]*$/u.test(stem)) {
      wrong.push(`${FIXTURES}/${place}: a fixture's name is UpperCamelCase, of letters and digits`);
    } else found.push({ side: parts[0] as Side, name: stem, path });
  }
  if (!found.length) wrong.push(`${folder} has no fixture`);
  return [found, wrong];
}

function write(path: string, text: string): void {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, text);
}

/** Writes the project: the crate's lemmas as the library `Rattle`, and the fixtures as the library `laws`. Returns the fixtures' `src`. */
export function layOut(work: string, lib: string, crate: string, crateDir: string, found: Fixture[]): string {
  const std = { std: lib, native: join(lib, "native") };
  const project = (name: string, mounts: Record<string, string>) => {
    write(join(work, name, "antt-project.json"), JSON.stringify({ name, mounts, "native-extensions": ["nat"] }));
    return join(work, name, "src");
  };
  const rattle = project("Rattle", std);
  write(join(rattle, "Lib.antt"), `pub mod ${crate}\n`);
  write(join(rattle, `${crate}.antt`), "pub mod specs\n");
  write(join(rattle, crate, "specs.antt"), "pub mod Lemmas\n");
  const specs = join(rattle, crate, "specs");
  mkdirSync(join(specs, "Lemmas"), { recursive: true });
  copyFileSync(join(crateDir, "specs", "Lemmas.antt"), join(specs, "Lemmas.antt"));
  const lemmas = join(crateDir, "lemmas");
  if (isDir(lemmas)) {
    for (const f of readdirSync(lemmas).filter((f) => f.endsWith(".antt"))) copyFileSync(join(lemmas, f), join(specs, "Lemmas", f));
  }
  const laws = project("laws", { ...std, Rattle: "../Rattle" });
  const sides = [...new Set(found.map((f) => f.side))].sort();
  write(join(laws, "Lib.antt"), sides.map((s) => `mod ${s}\n`).join(""));
  for (const side of sides) {
    write(join(laws, `${side}.antt`), found.filter((f) => f.side === side).map((f) => `mod ${f.name}\n`).join(""));
  }
  for (const f of found) write(join(laws, f.side, `${f.name}.antt`), readFileSync(f.path, "utf8"));
  return laws;
}

/** `antt report` on the fixtures, as data. It trusts what the folder `cache` holds, if one is given. */
export type Checker = (antt: string, src: string, jobs: number, cache: string | null) => Report;

export const check: Checker = (antt, src, jobs, cache) => {
  const ran = spawnSync(antt, ["report", ...(cache ? [] : ["--no-cache"]), "-j", String(jobs), src], {
    env: cache ? { ...process.env, ANTT_CACHE_DIR: cache } : process.env,
    encoding: "utf8",
    maxBuffer: 1 << 30,
  });
  try {
    return JSON.parse(ran.stdout) as Report;
  } catch {
    throw new LawError(`error: \`antt report\` gave no report (exit ${ran.status}):\n${(ran.stdout ?? "").slice(-2000)}${(ran.stderr ?? "").slice(-2000)}`);
  }
};

export class LawError extends Error {}

/** Checks the fixtures of crate `crate` at `crateDir`. Returns how many things are wrong. */
export function run(
  antt: string,
  lib: string,
  crate: string,
  crateDir: string,
  opts: { jobs?: number; cache?: string | null; out?: (line: string) => void; checker?: Checker } = {},
): number {
  const { jobs = 4, cache = null, out = (l: string) => console.log(l), checker = check } = opts;
  const [found, wrong] = fixtures(join(crateDir, FIXTURES));
  const headers = new Map<string, [Fixture, Header]>();
  for (const f of found) {
    try {
      const header = parseHeader(readFileSync(f.path, "utf8"));
      if (header.expect !== f.side) throw new HeaderError(`the header says ${header.expect}, and the file is in ${FIXTURES}/${f.side}`);
      headers.set(`${f.side}/${f.name}`, [f, header]);
    } catch (e) {
      if (!(e instanceof HeaderError)) throw e;
      wrong.push(`${FIXTURES}/${f.side}/${f.name}.antt: ${e.message}`);
    }
  }
  if (found.length) {
    const work = mkdtempSync(join(tmpdir(), "law_fixtures-"));
    let report: Report;
    try {
      report = checker(antt, layOut(work, lib, crate, crateDir, found), jobs, cache);
    } finally {
      rmSync(work, { recursive: true, force: true });
    }
    const modules = new Map(report.modules.map((m) => [m.name, m]));
    if (report.caught.length) wrong.push(`AnTT caught a fault of its own: ${report.caught[0]?.what}`);
    for (const [name, m] of modules) {
      if (m.library !== "laws" && m.verdict !== "accepted") wrong.push(`${name}, which a fixture imports, isn't accepted by AnTT alone (${m.verdict})`);
    }
    for (const [key, [f, header]] of headers) {
      const m = modules.get(`laws.${f.side}.${f.name}`);
      const told = m ? judge(header, m) : ["AnTT didn't check it"];
      out(`${told.length ? "FAIL" : "ok  "} ${crate}: ${FIXTURES}/${key}.antt`);
      wrong.push(...told.map((t) => `${FIXTURES}/${key}.antt: ${t}`));
    }
  }
  for (const w of wrong) out(`error: ${crate}: ${w}`);
  out(`${crate}: ${found.length} fixtures, ${wrong.length} errors`);
  return wrong.length;
}

/** The crates that have a fixtures/ folder: name → absolute directory. */
export function cratesWithFixtures(root: string = ROOT): Map<string, string> {
  const out = new Map<string, string>();
  for (const [name, dir] of [...crateDirs(root)].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))) {
    if (isDir(join(root, dir, FIXTURES))) out.set(name, join(root, dir));
  }
  return out;
}

const USAGE = "usage: law_fixtures.ts [-h] [--no-cache] [--jobs N] [CRATE ...]";

export function main(argv: string[]): number {
  let cache: string | null = join(ROOT, "build", "laws-cache");
  let jobs = 4;
  const names: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] as string;
    if (a === "-h" || a === "--help") {
      console.log(USAGE);
      return 0;
    } else if (a === "--no-cache") cache = null;
    else if (a === "--jobs") {
      jobs = Number(argv[++i]);
      if (!Number.isInteger(jobs) || jobs < 1) {
        console.error(`${USAGE}\nlaw_fixtures.ts: error: --jobs takes a whole number`);
        return 2;
      }
    } else names.push(a);
  }
  const all = cratesWithFixtures();
  const chosen = names.length ? names : [...all.keys()];
  for (const n of chosen) {
    if (!all.has(n)) {
      console.error(`error: ${n} ${crateDirs().has(n) ? `has no ${FIXTURES}/ folder` : "isn't a crate"}`);
      return 2;
    }
  }
  const antt = anttBinary();
  if (!existsSync(antt)) {
    console.error(`error: ${antt} is missing: Rattle's bootstrap builds it (docs/TOOLCHAIN.md), and tools/shell/spec_check.sh needs it too`);
    return 1;
  }
  const lib = anttLib();
  if (cache) mkdirSync(cache, { recursive: true });
  let wrong = 0;
  try {
    for (const n of chosen) wrong += run(antt, lib, n, all.get(n) as string, { jobs, cache });
  } catch (e) {
    if (e instanceof LawError) {
      console.error(e.message);
      return 1;
    }
    throw e;
  }
  return wrong ? 1 : 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
