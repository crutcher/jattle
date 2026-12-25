#!/usr/bin/env bun
/**
 * Conformance profiles (#1536; ADR 0008; docs/design/fidelity.md, "Conformance profiles"): the Julias
 * an expectation can be written for, as data, and which expectation file a profile reads.
 *
 *     bun tools/typescript/src/profiles.ts list
 *         each profile, a line: its name, `reference` or `-`, and its binary's version, or `no binary`.
 *     bun tools/typescript/src/profiles.ts show PROFILE
 *         the profile, as JSON.
 *     bun tools/typescript/src/profiles.ts expectation [--profile PROFILE] FILE...
 *         for each expectation FILE (`X.out`, `X.err`, `X.tokens`, `X.tree`, `X.green`, `X.merged`), the
 *         file PROFILE reads, a line each: `FILE@PROFILE` if there is one, else FILE.
 *     bun tools/typescript/src/profiles.ts command PROFILE
 *         the command that runs PROFILE's Julia, one word a line. Exits 2 for a profile with no binary.
 *     bun tools/typescript/src/profiles.ts record [--profile PROFILE] TARGET
 *         stdin, what PROFILE's Julia gives for the expectation TARGET, recorded: for the reference,
 *         written to TARGET; for another profile, written to `TARGET@PROFILE` only if it differs from
 *         TARGET, and a `TARGET@PROFILE` that has come to equal TARGET is deleted. Prints what it did
 *         when it changed a file. `tests/conformance/regenerate.sh --profile` records through this.
 *     bun tools/typescript/src/profiles.ts check
 *         checks the profiles and every `...@PROFILE` file under tests/conformance. Exits 1 with the
 *         problems on stderr.
 *
 * PROFILE defaults to the reference profile. An unknown profile, or a use a profile can't serve, exits 2.
 *
 * **A profile** is a file, `tests/conformance/profiles/NAME.toml` (its README says how to add one): its
 * binary (version, the commit it was built from, where a copy is kept), platform, command line, and
 * where its table of the system image's module build ids is (the type-hash rule reads it, #1610). One
 * profile is the reference: every expectation without a tag is written for it. `tools/reference_julia`
 * and `tools/reference_julia_flags` stay the files the tools read for the reference; `check` holds the
 * reference profile's version and flags equal to them.
 *
 * **An expectation for another profile** sits beside the reference's, named for the profile:
 * `X.out@patched` beside `X.out`. It exists only where that profile's Julia writes something else, so a
 * profile costs files only where it differs. A version-tagged expectation (`X.out@1.15`) is the same
 * thing, with the version as the profile's name.
 *
 * **A profile with no binary** (`arm64` today) is a name held for later. It can be listed and shown; it
 * can't be run, and `command` says so rather than run some other Julia in its place.
 */
import { existsSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { basename, join, relative } from "node:path";
import { referenceFlags, referenceJulia, ROOT } from "../lib/toolkit.ts";

/** A profile's Julia binary: its version, the commit it was built from, and where a copy is kept. */
export type Binary = { version: string; commit: string; url: string };
/** A profile (`tests/conformance/profiles/NAME.toml`). */
export type Profile = {
  name: string;
  reference: boolean;
  /** Absent for a profile that is only a name yet. */
  binary: Binary | null;
  platform: { arch: string; features: string[] };
  /** The command line after `julia`. */
  flags: string[];
  /** The system image's module build ids: the generated table, and what generates it. Paths from the root. */
  buildIds: { table: string; generator: string } | null;
};

/** A profile that can't be read, isn't known, or can't serve what was asked. */
export class ProfileError extends Error {}

export const CONFORMANCE = join(ROOT, "tests", "conformance");
/** The profiles' folder. `VERNE_PROFILES` names another, for a trial of a profile that isn't committed. */
export const PROFILES = process.env.VERNE_PROFILES ?? join(CONFORMANCE, "profiles");

/** A profile's name: lower-case letters, digits, `.`, `_` and `-`, so that it can follow `@` in a file's name. */
const NAME = /^[a-z0-9][a-z0-9._-]*$/;

const isRecord = (x: unknown): x is Record<string, unknown> => typeof x === "object" && x !== null && !Array.isArray(x);

function text(table: Record<string, unknown>, key: string, where: string): string {
  const v = table[key];
  if (typeof v !== "string" || v === "") throw new ProfileError(`${where}: \`${key}\` is missing, or isn't text`);
  return v;
}

function texts(table: Record<string, unknown>, key: string, where: string): string[] {
  const v = table[key];
  if (!Array.isArray(v) || v.some((x) => typeof x !== "string" || x === "")) throw new ProfileError(`${where}: \`${key}\` is missing, or isn't a list of text`);
  return v as string[];
}

function section(table: Record<string, unknown>, key: string, where: string): Record<string, unknown> | null {
  const v = table[key];
  if (v === undefined) return null;
  if (!isRecord(v)) throw new ProfileError(`${where}: \`[${key}]\` isn't a table`);
  return v;
}

/** The profile in `source`, the text of the file `NAME.toml`, checked: its `name` is the file's. */
export function parseProfile(name: string, source: string): Profile {
  const where = `${name}.toml`;
  if (!NAME.test(name)) throw new ProfileError(`${where}: a profile's name is lower-case letters, digits, \`.\`, \`_\` and \`-\``);
  let raw: unknown;
  try {
    raw = Bun.TOML.parse(source);
  } catch (e) {
    throw new ProfileError(`${where}: ${(e as Error).message}`);
  }
  if (!isRecord(raw)) throw new ProfileError(`${where}: not a table`);
  if (text(raw, "name", where) !== name) throw new ProfileError(`${where}: \`name\` is \`${String(raw.name)}\`, not the file's`);
  if (raw.reference !== undefined && typeof raw.reference !== "boolean") throw new ProfileError(`${where}: \`reference\` isn't true or false`);
  const binary = section(raw, "binary", where);
  const platform = section(raw, "platform", where);
  const command = section(raw, "command", where);
  const ids = section(raw, "build_ids", where);
  if (platform === null) throw new ProfileError(`${where}: no \`[platform]\``);
  if (command === null) throw new ProfileError(`${where}: no \`[command]\``);
  return {
    name,
    reference: raw.reference === true,
    binary: binary === null ? null : { version: text(binary, "version", where), commit: text(binary, "commit", where), url: text(binary, "url", where) },
    platform: { arch: text(platform, "arch", where), features: texts(platform, "features", where) },
    flags: texts(command, "flags", where),
    buildIds: ids === null ? null : { table: text(ids, "table", where), generator: text(ids, "generator", where) },
  };
}

/** The profiles of a folder (`tests/conformance/profiles`), by name, in name order. */
export function profiles(dir: string = PROFILES): Map<string, Profile> {
  const out = new Map<string, Profile>();
  for (const file of readdirSync(dir).sort()) {
    if (!file.endsWith(".toml")) continue;
    const name = file.slice(0, -".toml".length);
    out.set(name, parseProfile(name, readFileSync(join(dir, file), "utf8")));
  }
  return out;
}

/** The reference profile: the one every untagged expectation is written for. */
export function referenceOf(all: Map<string, Profile>): Profile {
  const found = [...all.values()].filter((p) => p.reference);
  if (found.length !== 1) throw new ProfileError(`${found.length} reference profiles (${found.map((p) => p.name).join(", ") || "none"}): there is exactly one`);
  return found[0] as Profile;
}

/** The profile named `name`, or the reference profile for no name. */
export function profileNamed(all: Map<string, Profile>, name?: string): Profile {
  if (name === undefined) return referenceOf(all);
  const found = all.get(name);
  if (found === undefined) throw new ProfileError(`no profile \`${name}\`: the profiles are ${[...all.keys()].join(", ")}`);
  return found;
}

/** A tagged expectation's parts: `X.out@patched` is `X.out` for `patched`. Null for a path with no tag. */
export function tagOf(path: string): { base: string; profile: string } | null {
  const name = basename(path);
  const at = name.lastIndexOf("@");
  if (at <= 0) return null;
  return { base: path.slice(0, path.length - (name.length - at)), profile: name.slice(at + 1) };
}

/** The tagged file of an expectation for a profile: `X.out@patched`. */
export const tagged = (expectation: string, profile: Profile) => `${expectation}@${profile.name}`;

/**
 * The file `profile` reads for an expectation: its own, `FILE@PROFILE`, if there is one, else the
 * reference's, `FILE`. The reference profile always reads `FILE`. A path that already has a tag is
 * refused: the caller names the expectation, and the profile picks the file.
 */
export function expectationFor(expectation: string, profile: Profile, exists: (path: string) => boolean = existsSync): string {
  if (tagOf(expectation) !== null) throw new ProfileError(`${expectation}: name the expectation without its \`@PROFILE\` tag`);
  if (profile.reference) return expectation;
  const own = tagged(expectation, profile);
  return exists(own) ? own : expectation;
}

/** What `record` did to the profile's file: nothing is `kept`. */
export type Recorded = "written" | "deleted" | "kept";

/**
 * Records what a profile's Julia gives for an expectation, `bytes`:
 * - the reference's is the expectation itself, written if it changed;
 * - another profile's is written to its own file only if it differs from the reference's, and its own
 *   file is deleted once it equals the reference's. So regenerating under a profile leaves files only
 *   where the profile differs.
 * A profile's expectation with no reference beside it is refused: regenerate the reference first.
 */
export function record(expectation: string, bytes: Uint8Array, profile: Profile): Recorded {
  if (tagOf(expectation) !== null) throw new ProfileError(`${expectation}: name the expectation without its \`@PROFILE\` tag`);
  const same = (path: string) => existsSync(path) && readFileSync(path).equals(Buffer.from(bytes));
  if (profile.reference) {
    if (same(expectation)) return "kept";
    writeFileSync(expectation, bytes);
    return "written";
  }
  if (!existsSync(expectation)) throw new ProfileError(`${expectation}: no reference expectation to compare \`${profile.name}\`'s with; regenerate the reference first`);
  const own = tagged(expectation, profile);
  if (same(expectation)) {
    if (!existsSync(own)) return "kept";
    rmSync(own);
    return "deleted";
  }
  if (same(own)) return "kept";
  writeFileSync(own, bytes);
  return "written";
}

/** The environment variable that names a profile's Julia binary: `VERNE_JULIA_PATCHED` for `patched`. */
export const binaryVariable = (profile: Profile) => `VERNE_JULIA_${profile.name.toUpperCase().replace(/[^A-Z0-9]/g, "_")}`;

/** How `command` finds and questions a Julia: replaced in tests. */
export type Finder = {
  /** The reference's command, as `tools/shell/julia_probe.sh --command` gives it, or why there is none. */
  reference: () => string[];
  /** A binary's version and commit, or null if it doesn't run. */
  identity: (binary: string) => { version: string; commit: string } | null;
  env: Record<string, string | undefined>;
};

export const FINDER: Finder = {
  reference: () => {
    const out = spawnSync(join(ROOT, "tools", "shell", "julia_probe.sh"), ["--command"], { encoding: "utf8", timeout: 300_000 });
    if (out.error !== undefined || out.status !== 0) throw new ProfileError(`no reference Julia: ${(out.stderr ?? "").trim() || "tools/shell/julia_probe.sh failed"}`);
    return out.stdout.split("\n").filter((w) => w !== "");
  },
  identity: (binary) => {
    const out = spawnSync(binary, ["--startup-file=no", "-e", "print(VERSION, ' ', Base.GIT_VERSION_INFO.commit)"], { cwd: ROOT, encoding: "utf8", timeout: 120_000 });
    if (out.error !== undefined || out.status !== 0) return null;
    const [version, commit] = out.stdout.trim().split(" ");
    return version !== undefined && commit !== undefined ? { version, commit } : null;
  },
  env: process.env,
};

/**
 * The command that runs a profile's Julia: the binary, then the profile's flags.
 * - The reference's is the one finder's (`tools/shell/julia_probe.sh`, #1772), which checks its version.
 * - Another profile's binary is named by its variable (`binaryVariable`), and must be the profile's
 *   own: the version and the commit the profile records. Another Julia in its place is refused.
 * - A profile with no binary is refused.
 */
export function commandOf(profile: Profile, finder: Finder = FINDER): string[] {
  if (profile.binary === null) throw new ProfileError(`profile \`${profile.name}\` has no binary: it is a name held for later, and can't be run`);
  if (profile.reference) return finder.reference();
  const variable = binaryVariable(profile);
  const binary = finder.env[variable];
  if (binary === undefined || binary === "") throw new ProfileError(`profile \`${profile.name}\`: set ${variable} to its Julia binary (${profile.binary.url})`);
  const got = finder.identity(binary);
  if (got === null) throw new ProfileError(`profile \`${profile.name}\`: ${binary} (${variable}) doesn't run`);
  if (got.version !== profile.binary.version || got.commit !== profile.binary.commit) {
    throw new ProfileError(`profile \`${profile.name}\`: ${binary} is Julia ${got.version} at ${got.commit}, not ${profile.binary.version} at ${profile.binary.commit}`);
  }
  return [binary, ...profile.flags];
}

/** Every file under `dir`, by its path, in name order. */
function filesUnder(dir: string): string[] {
  const out: string[] = [];
  for (const entry of readdirSync(dir).sort()) {
    const path = join(dir, entry);
    if (statSync(path).isDirectory()) out.push(...filesUnder(path));
    else out.push(path);
  }
  return out;
}

/** What `check` reads beside the profiles: replaced in tests. */
export type Facts = { referenceVersion: string; referenceFlags: string[]; root: string };

/**
 * What is wrong with the profiles of `dir` and the tagged expectations under `corpus`, a line each:
 * - there is exactly one reference profile, it has a binary, and its version and flags are the files
 *   the tools read (`tools/reference_julia`, `tools/reference_julia_flags`);
 * - a profile's build-id table and its generator exist;
 * - each `X@PROFILE` file names a profile, which isn't the reference (the reference's expectations have
 *   no tag); sits beside `X`; and differs from it, since a profile has a file only where it differs.
 */
export function problems(dir: string = PROFILES, corpus: string = CONFORMANCE, facts?: Facts): string[] {
  const f = facts ?? { referenceVersion: referenceJulia(), referenceFlags: referenceFlags(), root: ROOT };
  const shown = (path: string) => relative(f.root, path);
  let all: Map<string, Profile>;
  let reference: Profile;
  try {
    all = profiles(dir);
    reference = referenceOf(all);
  } catch (e) {
    return [(e as Error).message];
  }
  const out: string[] = [];
  if (reference.binary === null) out.push(`${reference.name}: the reference profile has no binary`);
  else if (reference.binary.version !== f.referenceVersion) out.push(`${reference.name}: its version is ${reference.binary.version}, and tools/reference_julia says ${f.referenceVersion}`);
  if (reference.flags.join(" ") !== f.referenceFlags.join(" ")) out.push(`${reference.name}: its flags are \`${reference.flags.join(" ")}\`, and tools/reference_julia_flags says \`${f.referenceFlags.join(" ")}\``);
  for (const p of all.values()) {
    for (const path of p.buildIds === null ? [] : [p.buildIds.table, p.buildIds.generator]) {
      if (!existsSync(join(f.root, path))) out.push(`${p.name}: no file ${path}`);
    }
  }
  for (const path of filesUnder(corpus)) {
    const tag = tagOf(path);
    if (tag === null || path.startsWith(dir + "/")) continue;
    const profile = all.get(tag.profile);
    if (profile === undefined) out.push(`${shown(path)}: no profile \`${tag.profile}\``);
    else if (profile.reference) out.push(`${shown(path)}: \`${tag.profile}\` is the reference profile, whose expectations have no tag`);
    if (!existsSync(tag.base)) out.push(`${shown(path)}: no ${shown(tag.base)} beside it`);
    else if (readFileSync(tag.base).equals(readFileSync(path))) out.push(`${shown(path)}: the same bytes as ${shown(tag.base)}; a profile has a file only where it differs`);
  }
  return out;
}

const USAGE = `usage: bun tools/typescript/src/profiles.ts list
       bun tools/typescript/src/profiles.ts show PROFILE
       bun tools/typescript/src/profiles.ts expectation [--profile PROFILE] FILE...
       bun tools/typescript/src/profiles.ts command PROFILE
       bun tools/typescript/src/profiles.ts record [--profile PROFILE] TARGET
       bun tools/typescript/src/profiles.ts check`;

export type Io = { out: (line: string) => void; err: (line: string) => void };
const IO: Io = { out: (line) => console.log(line), err: (line) => console.error(line) };

/** The command line. `dir` and `finder` are the tests' to replace. */
export function main(argv: string[], io: Io = IO, dir: string = PROFILES, finder: Finder = FINDER, stdin: () => Buffer = () => readFileSync(0)): number {
  const [verb, ...rest] = argv;
  try {
    if (verb === "check" && rest.length === 0) {
      const found = dir === PROFILES ? problems() : problems(dir, dir);
      for (const line of found) io.err(line);
      return found.length === 0 ? 0 : 1;
    }
    const all = profiles(dir);
    if (verb === "list" && rest.length === 0) {
      for (const p of all.values()) io.out(`${p.name}\t${p.reference ? "reference" : "-"}\t${p.binary === null ? "no binary" : p.binary.version}`);
      return 0;
    }
    if (verb === "show" && rest.length === 1) {
      io.out(JSON.stringify(profileNamed(all, rest[0]), null, 2));
      return 0;
    }
    if (verb === "command" && rest.length === 1) {
      for (const word of commandOf(profileNamed(all, rest[0]), finder)) io.out(word);
      return 0;
    }
    if (verb === "expectation" || verb === "record") {
      let name: string | undefined;
      if (rest[0] === "--profile") {
        name = rest[1];
        if (name === undefined) throw new ProfileError("--profile needs a profile");
        rest.splice(0, 2);
      }
      if (rest.length === 0) throw new ProfileError("no expectation named");
      const profile = profileNamed(all, name);
      if (verb === "expectation") {
        for (const file of rest) io.out(expectationFor(file, profile));
        return 0;
      }
      if (rest.length !== 1) throw new ProfileError("record takes one expectation");
      const target = rest[0] as string;
      const did = record(target, stdin(), profile);
      if (did !== "kept") io.out(`${did}: ${profile.reference ? target : tagged(target, profile)}`);
      return 0;
    }
  } catch (e) {
    if (!(e instanceof ProfileError)) throw e;
    io.err(`profiles.ts: ${e.message}`);
    return 2;
  }
  io.err(USAGE);
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
