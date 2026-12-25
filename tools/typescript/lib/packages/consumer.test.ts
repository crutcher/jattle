import { afterAll, beforeAll, beforeEach, expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pack, read, write } from "./archive.ts";
import {
  add,
  bazelrcWithRegistry,
  type Context,
  GENERATED_HEADER,
  moduleDependencies,
  moduleWithDependency,
  newPackage,
  rattlePath,
  readManifest,
  sync,
  tomlWithDependency,
} from "./consumer.ts";
import { readLock } from "./lock.ts";
import { showsTheSame, update } from "./update.ts";
import { generated, manifest, moduleName, parse, toToml } from "./manifest.ts";

const COMMIT = "a".repeat(40);
const OTHER = "b".repeat(40);

type Entry = Record<string, unknown>;

const version = (number = "0.1.0", deps: Record<string, string> = {}, more: Entry = {}): Entry => ({
  version: number,
  yanked: "",
  rattle: COMMIT,
  dependencies: deps,
  ...more,
});

let packages: Record<string, Entry[]> = {};
let kinds: Record<string, string> = {};
let archives: Record<string, Uint8Array> = {};
let server: ReturnType<typeof Bun.serve>;
let url = "";
let temp = "";
let here = "";
let out: string[] = [];
let err: string[] = [];
let ctx: Context;

const file = (name: string) => readFileSync(join(here, name), "utf8");
const put = (name: string, text: string) => writeFileSync(join(here, name), text);

function git(folder: string, ...words: string[]): string {
  const result = Bun.spawnSync(["git", "-C", folder, "-c", "user.name=t", "-c", "user.email=t@t", ...words], {
    env: { PATH: process.env["PATH"] ?? "", HOME: folder, GIT_CONFIG_NOSYSTEM: "1" },
  });
  if (result.exitCode !== 0) throw new Error(result.stderr.toString());
  return result.stdout.toString().trim();
}

beforeAll(() => {
  server = Bun.serve({
    port: 0,
    hostname: "127.0.0.1",
    fetch(request) {
      const path = new URL(request.url).pathname;
      if (path.startsWith("/dl/")) {
        const found = archives[path.slice("/dl/".length)];
        return found ? new Response(new Uint8Array(found)) : new Response("", { status: 404 });
      }
      const name = path.replace("/api/v1/packages/", "");
      const versions = packages[name];
      if (!versions) return Response.json({ error: "There is no such package." }, { status: 404 });
      return Response.json({ name, kind: kinds[name], latest: versions[0]?.["version"], versions });
    },
  });
  url = `http://127.0.0.1:${server.port}`;
});
afterAll(() => void server.stop(true));
beforeEach(() => {
  if (temp) rmSync(temp, { recursive: true, force: true });
  temp = mkdtempSync(join(tmpdir(), "consumer-"));
  here = join(temp, "work");
  mkdirSync(here);
  [packages, kinds, archives] = [{}, {}, {}];
  [out, err] = [[], []];
  ctx = { cwd: here, env: { HOME: join(temp, "home") }, out: (l) => out.push(l), err: (l) => err.push(l) };
});
afterAll(() => rmSync(temp, { recursive: true, force: true }));

function rattle(): string {
  const folder = join(temp, "rattle");
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, "MODULE.bazel"), 'module(name = "rattle")\n');
  git(folder, "init", "-q");
  git(folder, "add", "MODULE.bazel");
  git(folder, "commit", "-qm", "m");
  return folder;
}

test("add to a MODULE.bazel", async () => {
  packages = { "acme/nat": [version("0.2.0"), version()], "acme/list": [version("0.1.0", { "acme/nat": "0.1.0" })] };
  await expect(add(ctx, url, "acme/list")).rejects.toThrow("no maston.toml, MODULE.bazel or antt-project.json");
  put("MODULE.bazel", 'module(name = "me")\n');
  put(".bazelrc", "common --registry=https://bcr.bazel.build\nbuild -c opt\n");
  await add(ctx, url, "acme/list");
  expect(out).toContain('deps = ["@acme.list//:list"]');
  expect(err.join()).toContain('also needs bazel_dep(name = "rattle")');
  await expect(add(ctx, url, "acme/list", { test: true })).rejects.toThrow("--test needs a maston.toml");
  await add(ctx, url, "acme/nat@0.1.0");
  await add(ctx, url, "acme/nat");
  const module = file("MODULE.bazel");
  expect(module.split('name = "acme.nat"').length).toBe(2);
  expect(module).toContain('bazel_dep(name = "acme.nat", version = "0.2.0")');
  expect(file(".bazelrc")).toBe(
    `common --registry=${url}/bazel\ncommon --registry=https://bcr.bazel.build\nbuild -c opt\n`,
  );
});

test("add refuses a second crate of a name", async () => {
  packages = {
    "acme/types": [version()],
    "other/types": [version()],
    "other/user": [version("0.1.0", { "other/types": "0.1.0" })],
  };
  const before = 'bazel_dep(name = "acme.types", version = "0.1.0")\n';
  put("MODULE.bazel", before);
  await expect(add(ctx, url, "other/user")).rejects.toThrow("both crates named `types`");
  expect(file("MODULE.bazel")).toBe(before);
});

const MASTON_TOML = `[package]
name = "acme/thing"
version = "0.1.0"
description = "A thing"
license = "MIT"

[toolchain]
rattle = "${COMMIT}"
rules = "0.1.0"

# keep me
[dependencies]
"acme/nat" = "0.1.0"  # old

[build]
const_eval = true
`;

test("add to a maston.toml keeps the rest of the file", async () => {
  packages = { "acme/nat": [version("0.2.0", {}, { rattle: OTHER }), version()], "acme/expect": [version()] };
  put("maston.toml", MASTON_TOML);
  await add(ctx, url, "acme/nat");
  expect(err.join()).toContain("warning");
  expect(out).toContain("run `packages.ts sync` to write the Bazel files");
  await add(ctx, url, "acme/expect", { test: true });
  expect(file("maston.toml")).toContain("# keep me");
  expect(file("maston.toml")).toContain('"acme/nat" = "0.2.0"  # old');
  expect(parse(file("maston.toml")).testDependencies).toEqual({ "acme/expect": "0.1.0" });
  await add(ctx, url, "acme/expect");
  expect(parse(file("maston.toml")).dependencies["acme/expect"]).toBe("0.1.0");
  expect(parse(file("maston.toml")).testDependencies).toEqual({});
  expect(file(".bazelrc")).toContain(`${url}/bazel`);
});

test("add refuses what there is nothing to add", async () => {
  packages = { "antt/std": [version()], "acme/old": [version("0.1.0", {}, { yanked: "broken" })] };
  put("MODULE.bazel", "");
  await expect(add(ctx, url, "acme/old")).rejects.toThrow("every version of acme/old is yanked");
  await expect(add(ctx, url, "acme/old@0.9.0")).rejects.toThrow("there is no acme/old 0.9.0");
  await add(ctx, url, "acme/old@0.1.0");
  expect(err.join()).toContain("acme/old 0.1.0 is yanked: broken");
});

test("new, then sync", async () => {
  const folder = rattle();
  await newPackage(ctx, url, "acme/digits", { rattle: folder });
  for (const name of ["maston.toml", "README.md", "src/lib.rt", "specs/Lib.antt", ".bazelversion", ".bazelrc", ".gitignore"]) {
    expect(existsSync(join(here, "digits", name))).toBe(true);
  }
  expect(file("digits/proofs/Lib.antt")).toContain("\npub from Rattle.core.specs.Lemmas.Auto use auto as default_tactic\n");
  expect(file("digits/maston.toml")).toContain(git(folder, "rev-parse", "HEAD"));
  expect(file("digits/MODULE.bazel")).toContain(`local_path_override(module_name = "rattle", path = "${folder}")`);
  const packed = read(pack(join(here, "digits"), readManifest(ctx, "digits")));
  expect(new TextDecoder().decode(packed.files.get("MODULE.bazel"))).not.toContain("local_path_override");

  // The override that is there says where Rattle is, when nothing else does.
  await sync(ctx, url, "digits");
  expect(out.at(-1)).toBe("wrote digits/MODULE.bazel and digits/BUILD.bazel");
  put("digits/BUILD.bazel", "# mine\n");
  const module = file("digits/MODULE.bazel");
  await expect(sync(ctx, url, "digits")).rejects.toThrow("wasn't written by maston");
  expect(file("digits/BUILD.bazel")).toBe("# mine\n");
  expect(file("digits/MODULE.bazel")).toBe(module);
  await expect(newPackage(ctx, url, "acme/digits", { rattle: folder })).rejects.toThrow("there already");
  expect(module.startsWith(GENERATED_HEADER)).toBe(true);
});

test("where Rattle is", () => {
  const made = (name: string) => {
    const folder = join(temp, name);
    mkdirSync(folder, { recursive: true });
    writeFileSync(join(folder, "MODULE.bazel"), "");
    return folder;
  };
  expect(() => rattlePath(ctx)).toThrow("has no MODULE.bazel");
  const beside = made("rattle/rattle");
  expect(rattlePath(ctx)).toBe(beside);
  const user = made("user");
  put("user.bazelrc", `# x\ncommon --override_module=rattle=${user}\n`);
  expect(rattlePath(ctx)).toBe(user);
  ctx.env["RATTLE"] = made("env");
  expect(rattlePath(ctx)).toBe(join(temp, "env"));
  expect(rattlePath(ctx, made("given"))).toBe(join(temp, "given"));
});

test("textual edits", () => {
  expect(tomlWithDependency("[package]\n", "a/b", "1.0.0", "dependencies")).toBe('[package]\n\n[dependencies]\n"a/b" = "1.0.0"\n');
  expect(tomlWithDependency("[dependencies] # d\n# c\n\n[build]\n", "a/b", "1.0.0", "dependencies")).toBe(
    '[dependencies] # d\n"a/b" = "1.0.0"\n# c\n\n[build]\n',
  );
  expect(tomlWithDependency("[dependencies]\n'a/b' = '0.1.0'\n", "a/b", "1.0.0", "dependencies")).toBe(
    "[dependencies]\n'a/b' = \"1.0.0\"\n",
  );
  expect(tomlWithDependency("[dependencies]\n'a/b' = '0.1.0'\n", "c/d", "1.0.0", "theories")).toBe(
    "[dependencies]\n'a/b' = '0.1.0'\n\n[theories]\n\"c/d\" = \"1.0.0\"\n",
  );
  expect(moduleWithDependency('bazel_dep(name = "a.b",)', "a.b", "1.0.0")).toBe('bazel_dep(name = "a.b", version = "1.0.0")');
  expect(moduleWithDependency("x", "a.b", "1.0.0")).toBe('x\nbazel_dep(name = "a.b", version = "1.0.0")\n');
  expect([...moduleDependencies('bazel_dep(name = "a.b", version = "1.0.0")\nbazel_dep(name = "rattle")\n')]).toEqual([
    ["a/b", "1.0.0"],
  ]);
  expect(bazelrcWithRegistry("", "http://x")).toBe(
    "common --registry=http://x/bazel\ncommon --registry=https://bcr.bazel.build\n",
  );
});

// AnTT libraries.

/** Puts a theory in the registry, with its archive. */
function theory(name: string, theories: Record<string, string> = {}, number = "0.1.0"): void {
  const m = manifest({
    name, version: number, description: "A library", license: "MIT", rattle: COMMIT, kind: "theory", antt: ["std"], theories,
  });
  const files = [...generated(m), ["maston.toml", toToml(m)], ["src/Lib.antt", `-- ${name}\n`]] as [string, string][];
  archives[`${moduleName(name)}/${number}.tar.gz`] = write(new Map(files.map(([n, t]) => [n, new TextEncoder().encode(t)])));
  packages[name] = [version(number, {}, { theories, rules: "0.1.0" })];
  kinds[name] = "theory";
}

/** `acme/list`, which uses `acme/nat`, and Rattle with AnTT beside it. */
function library(): void {
  theory("acme/nat");
  theory("acme/list", { "acme/nat": "0.1.0" });
  ctx.env["RATTLE"] = rattle();
  mkdirSync(join(temp, "rattle/antt/lib"), { recursive: true });
}

const mounted = () => JSON.parse(file("antt-project.json")) as { mounts: Record<string, string> };
const fetched = (name: string) => file(`.maston/theories/${name}/src/Lib.antt`);

test("add a theory to a theory package, and sync puts .maston back", async () => {
  library();
  put("maston.toml", toToml(manifest({
    name: "acme/thing", version: "0.1.0", description: "A thing", license: "MIT", rattle: COMMIT, kind: "theory", antt: ["std"],
  })));
  await add(ctx, url, "acme/list");
  expect(parse(file("maston.toml")).theories).toEqual({ "acme/list": "0.1.0" });
  expect(mounted().mounts).toEqual({ std: ".maston/antt/lib", acme_list: ".maston/theories/acme/list" });
  expect([fetched("acme/list"), fetched("acme/nat")]).toEqual(["-- acme/list\n", "-- acme/nat\n"]);
  expect(existsSync(join(here, ".maston/antt/lib"))).toBe(true);
  expect(out).toEqual(["added acme/list 0.1.0", "from acme_list use ..."]);
  expect(existsSync(join(here, "MODULE.bazel"))).toBe(false);

  const before = file("antt-project.json");
  rmSync(join(here, ".maston"), { recursive: true });
  rmSync(join(here, "antt-project.json"));
  await sync(ctx, url);
  expect(file("antt-project.json")).toBe(before);
  expect(fetched("acme/nat")).toBe("-- acme/nat\n");
  await expect(add(ctx, url, "acme/nat", { test: true })).rejects.toThrow("--test is for a crate");
});

test.each([
  '{"name": "mine", "mounts": {}}\n',
  '{"name": "acme_thing", "mounts": {"other": "../other"}}\n',
  "[]\n",
  "{",
])("a hand-written antt-project.json stays beside a theory package: %s", async (project) => {
  library();
  const toml = toToml(manifest({
    name: "acme/thing", version: "0.1.0", description: "A thing", license: "MIT", rattle: COMMIT, kind: "theory",
  }));
  put("maston.toml", toml);
  put("antt-project.json", project);
  await expect(sync(ctx, url)).rejects.toThrow("antt-project.json");
  await expect(add(ctx, url, "acme/list")).rejects.toThrow("antt-project.json");
  expect([file("antt-project.json"), file("maston.toml")]).toEqual([project, toml]);
});

// With the package's own name and no mounts, a file that maston didn't write passes, and its other keys are lost.
test("a hand-written antt-project.json with no mounts stays", async () => {
  library();
  put("maston.toml", toToml(manifest({
    name: "acme/thing", version: "0.1.0", description: "A thing", license: "MIT", rattle: COMMIT, kind: "theory",
  })));
  const project = '{"name": "acme_thing", "edition": "1", "axioms": ["Prim.Axiom.lem"]}\n';
  put("antt-project.json", project);
  await sync(ctx, url).catch(() => {});
  expect(file("antt-project.json")).toBe(project);
});

const OWN = '{"name": "mine", "mounts": {"std": ".maston/antt/lib", "local": "../local"}, "axioms": ["a.b"]}\n';

test("add a theory to a plain AnTT project", async () => {
  library();
  put("antt-project.json", OWN);
  await add(ctx, url, "acme/list");
  expect(file("maston.toml")).toBe('[theories]\n"acme/list" = "0.1.0"\n');
  expect(JSON.parse(file("antt-project.json"))).toEqual({
    name: "mine",
    mounts: { std: ".maston/antt/lib", local: "../local", acme_list: ".maston/theories/acme/list" },
    axioms: ["a.b"],
  });
  expect(fetched("acme/nat")).toBe("-- acme/nat\n");

  rmSync(join(here, ".maston"), { recursive: true });
  await sync(ctx, url);
  expect(fetched("acme/list")).toBe("-- acme/list\n");
  // A theory that maston.toml no longer lists is mounted no more.
  put("maston.toml", '[theories]\n"acme/nat" = "0.1.0"\n');
  await sync(ctx, url);
  expect(Object.keys(mounted().mounts)).toEqual(["std", "local", "acme_nat"]);
  expect(existsSync(join(here, ".maston/theories/acme/list"))).toBe(false);
});

/** `acme/list` in two more versions, of which 0.2.0 isn't compatible with 0.1.0. */
function newer(): void {
  library();
  const old = packages["acme/list"] as Entry[];
  const all = ["0.2.0", "0.1.1"].flatMap((number) => {
    theory("acme/list", { "acme/nat": "0.1.0" }, number);
    return packages["acme/list"] as Entry[];
  });
  packages["acme/list"] = [...all, ...old];
}

test("maston.lock holds what was fetched, and refuses other bytes", async () => {
  library();
  put("antt-project.json", OWN);
  await add(ctx, url, "acme/list");
  const lock = file("maston.lock");
  expect([...readLock(lock)].map(([name, it]) => [name, it.version])).toEqual([["acme/list", "0.1.0"], ["acme/nat", "0.1.0"]]);
  await sync(ctx, url, ".", undefined, true);

  const nat = "acme.nat/0.1.0.tar.gz";
  const { files } = read(archives[nat] as Uint8Array);
  archives[nat] = write(new Map([...files, ["src/Lib.antt", new TextEncoder().encode("-- changed\n")]]));
  await expect(sync(ctx, url)).rejects.toThrow("acme/nat 0.1.0 isn't the one in maston.lock");
  expect([fetched("acme/nat"), file("maston.lock")]).toEqual(["-- acme/nat\n", lock]);

  put("maston.lock", "format = 2\n");
  await expect(sync(ctx, url)).rejects.toThrow("isn't of a format");
});

test("sync --locked refuses a maston.toml that has moved on", async () => {
  newer();
  put("antt-project.json", OWN);
  await add(ctx, url, "acme/list@0.1.0");
  put("maston.toml", '[theories]\n"acme/list" = "0.1.1"\n');
  await expect(sync(ctx, url, ".", undefined, true)).rejects.toThrow("maston.lock doesn't fit maston.toml");
  await sync(ctx, url);
  expect(readLock(file("maston.lock")).get("acme/list")?.version).toBe("0.1.1");
});

test("update takes what is compatible, and says what else there is", async () => {
  newer();
  put("antt-project.json", OWN);
  await add(ctx, url, "acme/list@0.1.0");
  out = [];
  await update(ctx, url, undefined);
  expect(out).toEqual([
    "acme/list 0.1.0 -> 0.1.1",
    "acme/list has 0.2.0, which may not be compatible with 0.1.1; --breaking takes it",
  ]);
  expect(readLock(file("maston.lock")).get("acme/list")?.version).toBe("0.1.1");
  await update(ctx, url, "acme/list", { breaking: true });
  expect(file("maston.toml")).toBe('[theories]\n"acme/list" = "0.2.0"\n');
  out = [];
  await update(ctx, url, undefined);
  expect(out).toEqual(["nothing to update"]);
  await expect(update(ctx, url, "acme/nat")).rejects.toThrow("nothing here depends on acme/nat");
});

test("update puts maston.toml back if it can't fetch the new version", async () => {
  newer();
  put("antt-project.json", OWN);
  await add(ctx, url, "acme/list@0.1.0");
  const before = file("maston.toml");
  delete archives["acme.list/0.1.1.tar.gz"];
  await expect(update(ctx, url, undefined)).rejects.toThrow("404");
  expect(file("maston.toml")).toBe(before);
});

test("update in a MODULE.bazel passes over versions that nobody should start with", async () => {
  const yanked = version("0.1.4", {}, { yanked: "wrong" });
  const failed = version("0.1.3", {}, { verdict: "failed" });
  packages = { "acme/nat": [yanked, failed, version("0.1.2-rc.1"), version("0.1.1"), version()] };
  put("MODULE.bazel", 'bazel_dep(name = "acme.nat", version = "0.1.0")\nbazel_dep(name = "rattle")\n');
  await update(ctx, url, undefined);
  expect(file("MODULE.bazel")).toBe('bazel_dep(name = "acme.nat", version = "0.1.1")\nbazel_dep(name = "rattle")\n');
});

test("whether an update changes what proofs read", () => {
  const entry = (number: string, contracts: string, commit = COMMIT) =>
    version(number, {}, { rattle: commit, record: { rattle: commit, contracts_sha256: contracts, interface_sha256: "i" } }) as never;
  const info = { versions: [entry("0.1.0", "c"), entry("0.1.1", "c"), entry("0.1.2", "d"), entry("0.1.3", ""), entry("0.1.4", "c", OTHER)] };
  expect(["0.1.1", "0.1.2", "0.1.3", "0.1.4", "9.9.9"].map((it) => showsTheSame(info, "0.1.0", it))).toEqual([true, false, undefined, undefined, undefined]);
});

test("a version that may not be compatible is used, with a warning", async () => {
  newer();
  theory("other/user", { "acme/list": "0.1.0" });
  put("antt-project.json", OWN);
  put("maston.toml", '[theories]\n"acme/list" = "0.2.0"\n"other/user" = "0.1.0"\n');
  await sync(ctx, url);
  expect(err.join()).toContain("other/user asks for acme/list 0.1.0, and gets 0.2.0, which may not be compatible");
});

test("a failed add leaves an AnTT project as it was", async () => {
  library();
  const project = '{"name": "mine", "mounts": {"acme_nat": "../nat"}}\n';
  put("antt-project.json", project);
  await expect(add(ctx, url, "acme/nat")).rejects.toThrow("already mounts another acme_nat");
  expect(existsSync(join(here, "maston.toml"))).toBe(false);
  delete archives["acme.nat/0.1.0.tar.gz"];
  put("maston.toml", "[theories]\n");
  await expect(add(ctx, url, "acme/list")).rejects.toThrow("404");
  expect([file("maston.toml"), file("antt-project.json")]).toEqual(["[theories]\n", project]);
  expect(existsSync(join(here, ".maston"))).toBe(false);
  expect(out).toEqual([]);
});

test("an AnTT project takes no crate", async () => {
  packages = { "acme/crate": [version()] };
  put("antt-project.json", "{}\n");
  await expect(add(ctx, url, "acme/crate")).rejects.toThrow("is a Rattle crate");
  expect(existsSync(join(here, "maston.toml"))).toBe(false);
});

test("add a theory to a crate's maston.toml", async () => {
  theory("acme/nat");
  theory("acme/six");
  put("maston.toml", MASTON_TOML);
  // MASTON_TOML has a crate of that name, and a name can't be both.
  await expect(add(ctx, url, "acme/nat")).rejects.toThrow("both a crate and a theory");
  expect(file("maston.toml")).toBe(MASTON_TOML);
  await add(ctx, url, "acme/six");
  expect(file("maston.toml")).toContain('# keep me\n[dependencies]\n"acme/nat" = "0.1.0"  # old\n');
  expect(parse(file("maston.toml")).theories).toEqual({ "acme/six": "0.1.0" });
  expect(out).toContain('theories = ["@acme.six//:six"], and in specs/ and proofs/: from acme_six use ...');
  await expect(add(ctx, url, "acme/six", { test: true })).rejects.toThrow("--test is for a crate");
});

test("add a theory to a MODULE.bazel", async () => {
  theory("acme/nat");
  put("MODULE.bazel", 'bazel_dep(name = "rattle")\nbazel_dep(name = "other.nat", version = "0.1.0")\n');
  await add(ctx, url, "acme/nat");
  expect(file("MODULE.bazel")).toEndWith(
    'bazel_dep(name = "maston.rules", version = "0.1.0")\nbazel_dep(name = "acme.nat", version = "0.1.0")\n',
  );
  expect(out).toContain('theories = ["@acme.nat//:nat"], and in specs/ and proofs/: from acme_nat use ...');
});

test("new --theory", async () => {
  const folder = rattle();
  mkdirSync(join(folder, "antt/lib"), { recursive: true });
  await newPackage(ctx, url, "acme/six", { rattle: folder, theory: true });
  expect(parse(file("six/maston.toml"))).toMatchObject({ kind: "theory", antt: ["std", "native"] });
  expect(file("six/src/Lib.antt")).toContain("double_sum");
  expect(file("six/.gitignore")).toBe("/.maston\n/antt-project.json\n");
  expect(JSON.parse(file("six/antt-project.json"))).toEqual({
    name: "acme_six",
    mounts: { std: ".maston/antt/lib", native: ".maston/antt/lib/native" },
    "native-extensions": ["nat"],
  });
  expect(existsSync(join(here, "six/.maston/antt/lib"))).toBe(true);
  for (const name of ["MODULE.bazel", "BUILD.bazel", "src/lib.rt", ".bazelrc"]) {
    expect(existsSync(join(here, "six", name))).toBe(false);
  }
  expect(out.at(-1)).toBe("made six/; check it with `cd six && antt check src`");
  expect(read(pack(join(here, "six"), readManifest(ctx, "six"))).manifest.kind).toBe("theory");
});

test("the rules are not added", async () => {
  packages = { "maston/rules": [version()] };
  kinds = { "maston/rules": "rules" };
  put("MODULE.bazel", "");
  await expect(add(ctx, url, "maston/rules")).rejects.toThrow("comes with the packages that need it");
});
