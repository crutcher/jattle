import { expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import {
  binaryVariable,
  commandOf,
  expectationFor,
  type Finder,
  main,
  parseProfile,
  problems,
  ProfileError,
  profileNamed,
  profiles,
  referenceOf,
  tagOf,
} from "./profiles.ts";

const REF = `name = "ref"
reference = true
[binary]
version = "1.14.0-rc1"
commit = "aaa"
url = "https://example.invalid/ref.tar.gz"
[platform]
arch = "x86_64"
features = ["fma"]
[command]
flags = ["-O1", "--startup-file=no"]
`;
const FIXED = `name = "fixed"
[binary]
version = "1.14.0-rc1.12"
commit = "bbb"
url = "https://example.invalid/fixed.tar.gz"
[platform]
arch = "x86_64"
features = ["fma"]
[command]
flags = ["-O1", "--startup-file=no"]
`;
const LATER = `name = "later"
[platform]
arch = "aarch64"
features = []
[command]
flags = ["-O1"]
`;

/** A fixture: a folder of profiles and a corpus beside it, from a map of paths to contents. */
function fixture(files: Record<string, string>): { root: string; dir: string; corpus: string } {
  const root = mkdtempSync(join(tmpdir(), "profiles-"));
  const all = { "profiles/ref.toml": REF, "profiles/fixed.toml": FIXED, "profiles/later.toml": LATER, ...files };
  for (const [path, body] of Object.entries(all)) {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), body);
  }
  return { root, dir: join(root, "profiles"), corpus: root };
}

const facts = (root: string) => ({ referenceVersion: "1.14.0-rc1", referenceFlags: ["-O1", "--startup-file=no"], root });

const finder = (env: Record<string, string>, identity: Record<string, { version: string; commit: string }> = {}): Finder => ({
  reference: () => ["julia-ref", "-O1", "--startup-file=no"],
  identity: (binary) => identity[binary] ?? null,
  env,
});

function run(argv: string[], dir: string, f: Finder = finder({})): { status: number; out: string[]; err: string[] } {
  const out: string[] = [];
  const err: string[] = [];
  const status = main(argv, { out: (l) => out.push(l), err: (l) => err.push(l) }, dir, f);
  return { status, out, err };
}

test("a profile is read from its file, and its name is the file's", () => {
  const p = parseProfile("fixed", FIXED);
  expect(p).toEqual({
    name: "fixed",
    reference: false,
    binary: { version: "1.14.0-rc1.12", commit: "bbb", url: "https://example.invalid/fixed.tar.gz" },
    platform: { arch: "x86_64", features: ["fma"] },
    flags: ["-O1", "--startup-file=no"],
    buildIds: null,
  });
  expect(parseProfile("later", LATER).binary).toBeNull();
  expect(() => parseProfile("other", FIXED)).toThrow(/`name` is `fixed`, not the file's/);
  expect(() => parseProfile("Fixed", FIXED)).toThrow(/a profile's name is/);
  expect(() => parseProfile("fixed", FIXED.replace('commit = "bbb"\n', ""))).toThrow(/`commit` is missing/);
  expect(() => parseProfile("later", LATER.replace("[command]\nflags = [\"-O1\"]\n", ""))).toThrow(/no `\[command\]`/);
  expect(() => parseProfile("later", "name = ")).toThrow(ProfileError);
});

test("there is exactly one reference profile, and it is the default", () => {
  const { dir } = fixture({});
  const all = profiles(dir);
  expect([...all.keys()]).toEqual(["fixed", "later", "ref"]);
  expect(referenceOf(all).name).toBe("ref");
  expect(profileNamed(all).name).toBe("ref");
  expect(profileNamed(all, "fixed").name).toBe("fixed");
  expect(() => profileNamed(all, "nope")).toThrow(/no profile `nope`: the profiles are fixed, later, ref/);
  const two = fixture({ "profiles/fixed.toml": FIXED.replace('name = "fixed"', 'name = "fixed"\nreference = true') });
  expect(() => referenceOf(profiles(two.dir))).toThrow(/2 reference profiles \(fixed, ref\)/);
});

test("the lookup order: a profile's own expectation if there is one, else the reference's", () => {
  const { root, dir } = fixture({ "run/a.out": "ok\n1\n", "run/a.out@fixed": "ok\n2\n", "run/b.out": "ok\n" });
  const all = profiles(dir);
  const a = join(root, "run/a.out");
  const b = join(root, "run/b.out");
  // The reference reads the untagged file, whatever else is there.
  expect(expectationFor(a, profileNamed(all))).toBe(a);
  // Another profile reads its own file where it has one,
  expect(expectationFor(a, profileNamed(all, "fixed"))).toBe(`${a}@fixed`);
  // and the reference's where it doesn't: here, and for a profile with no files at all.
  expect(expectationFor(b, profileNamed(all, "fixed"))).toBe(b);
  expect(expectationFor(a, profileNamed(all, "later"))).toBe(a);
  expect(() => expectationFor(`${a}@fixed`, profileNamed(all, "fixed"))).toThrow(/without its `@PROFILE` tag/);
  expect(run(["expectation", "--profile", "fixed", a, b], dir).out).toEqual([`${a}@fixed`, b]);
  expect(run(["expectation", a], dir).out).toEqual([a]);
  expect(run(["expectation", "--profile", "nope", a], dir).status).toBe(2);
});

test("a tag is what follows the last @ of a file's name", () => {
  expect(tagOf("run/a.out@fixed")).toEqual({ base: "run/a.out", profile: "fixed" });
  expect(tagOf("run/a.out@1.15")).toEqual({ base: "run/a.out", profile: "1.15" });
  expect(tagOf("run/a.out")).toBeNull();
  expect(tagOf("run@x/a.out")).toBeNull();
});

test("a profile with no binary is refused, not run as some other Julia", () => {
  const { dir } = fixture({});
  const all = profiles(dir);
  expect(() => commandOf(profileNamed(all, "later"), finder({}))).toThrow(/profile `later` has no binary/);
  const got = run(["command", "later"], dir);
  expect(got.status).toBe(2);
  expect(got.out).toEqual([]);
  expect(got.err.join("\n")).toContain("profile `later` has no binary");
  // It can still be listed and shown.
  expect(run(["list"], dir).out).toEqual(["fixed\t-\t1.14.0-rc1.12", "later\t-\tno binary", "ref\treference\t1.14.0-rc1"]);
  expect(JSON.parse(run(["show", "later"], dir).out.join("\n")).binary).toBeNull();
});

test("a profile's command is its own binary with its flags, checked by version and commit", () => {
  const { dir } = fixture({});
  const all = profiles(dir);
  const fixed = profileNamed(all, "fixed");
  expect(binaryVariable(fixed)).toBe("VERNE_JULIA_FIXED");
  expect(binaryVariable({ ...fixed, name: "1.15-rc" })).toBe("VERNE_JULIA_1_15_RC");
  expect(commandOf(profileNamed(all), finder({}))).toEqual(["julia-ref", "-O1", "--startup-file=no"]);
  expect(() => commandOf(fixed, finder({}))).toThrow(/set VERNE_JULIA_FIXED to its Julia binary/);
  expect(() => commandOf(fixed, finder({ VERNE_JULIA_FIXED: "/j" }))).toThrow(/\/j \(VERNE_JULIA_FIXED\) doesn't run/);
  const stock = { "/j": { version: "1.14.0-rc1", commit: "aaa" } };
  expect(() => commandOf(fixed, finder({ VERNE_JULIA_FIXED: "/j" }, stock))).toThrow(/is Julia 1.14.0-rc1 at aaa, not 1.14.0-rc1.12 at bbb/);
  const right = { "/j": { version: "1.14.0-rc1.12", commit: "bbb" } };
  expect(commandOf(fixed, finder({ VERNE_JULIA_FIXED: "/j" }, right))).toEqual(["/j", "-O1", "--startup-file=no"]);
  expect(run(["command", "fixed"], dir, finder({ VERNE_JULIA_FIXED: "/j" }, right)).out).toEqual(["/j", "-O1", "--startup-file=no"]);
});

test("check: the reference is the files the tools read, and a tagged file is a known profile's difference", () => {
  const good = fixture({ "run/a.out": "1\n", "run/a.out@fixed": "2\n" });
  expect(problems(good.dir, good.corpus, facts(good.root))).toEqual([]);
  expect(problems(good.dir, good.corpus, { ...facts(good.root), referenceVersion: "1.14.0" })).toEqual([
    "ref: its version is 1.14.0-rc1, and tools/reference_julia says 1.14.0",
  ]);
  expect(problems(good.dir, good.corpus, { ...facts(good.root), referenceFlags: ["-O2"] })).toEqual([
    "ref: its flags are `-O1 --startup-file=no`, and tools/reference_julia_flags says `-O2`",
  ]);
  const bad = fixture({
    "run/a.out": "1\n",
    "run/a.out@fixed": "1\n",
    "run/a.out@nope": "2\n",
    "run/a.out@ref": "2\n",
    "run/b.out@fixed": "2\n",
    "profiles/fixed.toml": `${FIXED}[build_ids]\ntable = "ids.rt"\ngenerator = "ids.jl"\n`,
  });
  expect(problems(bad.dir, bad.corpus, facts(bad.root))).toEqual([
    "fixed: no file ids.rt",
    "fixed: no file ids.jl",
    "run/a.out@fixed: the same bytes as run/a.out; a profile has a file only where it differs",
    "run/a.out@nope: no profile `nope`",
    "run/a.out@ref: `ref` is the reference profile, whose expectations have no tag",
    "run/b.out@fixed: no run/b.out beside it",
  ]);
  const none = fixture({ "profiles/ref.toml": REF.replace("reference = true\n", "") });
  expect(problems(none.dir, none.corpus, facts(none.root))).toEqual(["0 reference profiles (none): there is exactly one"]);
});

test("the repository's own profiles pass, and rc1 is the reference", () => {
  expect(problems()).toEqual([]);
  const all = profiles();
  expect(referenceOf(all).name).toBe("rc1");
  expect(all.get("arm64")?.binary).toBeNull();
});

test("a wrong command line is the usage, with status 2", () => {
  const { dir } = fixture({});
  expect(run([], dir).status).toBe(2);
  expect(run(["show"], dir).status).toBe(2);
  expect(run(["expectation"], dir).status).toBe(2);
  expect(run(["expectation", "--profile"], dir).status).toBe(2);
});
