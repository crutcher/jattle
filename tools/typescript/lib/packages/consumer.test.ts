import { afterAll, beforeAll, beforeEach, expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pack, read } from "./archive.ts";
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
import { parse } from "./manifest.ts";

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
      const name = new URL(request.url).pathname.replace("/api/v1/packages/", "");
      const versions = packages[name];
      if (!versions) return Response.json({ error: "There is no such package." }, { status: 404 });
      return Response.json({ name, latest: versions[0]?.["version"], versions });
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
  packages = {};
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
  await expect(add(ctx, url, "acme/list")).rejects.toThrow("no den.toml or MODULE.bazel");
  put("MODULE.bazel", 'module(name = "me")\n');
  put(".bazelrc", "common --registry=https://bcr.bazel.build\nbuild -c opt\n");
  await add(ctx, url, "acme/list");
  expect(out).toContain('deps = ["@acme.list//:list"]');
  expect(err.join()).toContain('also needs bazel_dep(name = "rattle")');
  await expect(add(ctx, url, "acme/list", { test: true })).rejects.toThrow("--test needs a den.toml");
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

const DEN_TOML = `[package]
name = "acme/thing"
version = "0.1.0"
description = "A thing"
license = "MIT"

[toolchain]
rattle = "${COMMIT}"

# keep me
[dependencies]
"acme/nat" = "0.1.0"  # old

[build]
const_eval = true
`;

test("add to a den.toml keeps the rest of the file", async () => {
  packages = { "acme/nat": [version("0.2.0", {}, { rattle: OTHER }), version()], "acme/expect": [version()] };
  put("den.toml", DEN_TOML);
  await add(ctx, url, "acme/nat");
  expect(err.join()).toContain("warning");
  expect(out).toContain("run `packages.ts sync` to write the Bazel files");
  await add(ctx, url, "acme/expect", { test: true });
  expect(file("den.toml")).toContain("# keep me");
  expect(file("den.toml")).toContain('"acme/nat" = "0.2.0"  # old');
  expect(parse(file("den.toml")).testDependencies).toEqual({ "acme/expect": "0.1.0" });
  await add(ctx, url, "acme/expect");
  expect(parse(file("den.toml")).dependencies["acme/expect"]).toBe("0.1.0");
  expect(parse(file("den.toml")).testDependencies).toEqual({});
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

test("new, then sync", () => {
  const folder = rattle();
  newPackage(ctx, url, "acme/digits", folder);
  for (const name of ["den.toml", "README.md", "src/lib.rt", "specs/Lib.antt", ".bazelversion", ".bazelrc", ".gitignore"]) {
    expect(existsSync(join(here, "digits", name))).toBe(true);
  }
  expect(file("digits/proofs/Lib.antt")).toContain("\npub from Rattle.core.specs.Lemmas.Auto use auto as default_tactic\n");
  expect(file("digits/den.toml")).toContain(git(folder, "rev-parse", "HEAD"));
  expect(file("digits/MODULE.bazel")).toContain(`local_path_override(module_name = "rattle", path = "${folder}")`);
  const packed = read(pack(join(here, "digits"), readManifest(ctx, "digits")));
  expect(new TextDecoder().decode(packed.files.get("MODULE.bazel"))).not.toContain("local_path_override");

  // The override that is there says where Rattle is, when nothing else does.
  sync(ctx, "digits");
  expect(out.at(-1)).toBe("wrote digits/MODULE.bazel and digits/BUILD.bazel");
  put("digits/BUILD.bazel", "# mine\n");
  const module = file("digits/MODULE.bazel");
  expect(() => sync(ctx, "digits")).toThrow("wasn't written by den");
  expect(file("digits/BUILD.bazel")).toBe("# mine\n");
  expect(file("digits/MODULE.bazel")).toBe(module);
  expect(() => newPackage(ctx, url, "acme/digits", folder)).toThrow("there already");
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
  expect(tomlWithDependency("[package]\n", "a/b", "1.0.0", false)).toBe('[package]\n\n[dependencies]\n"a/b" = "1.0.0"\n');
  expect(tomlWithDependency("[dependencies] # d\n# c\n\n[build]\n", "a/b", "1.0.0", false)).toBe(
    '[dependencies] # d\n"a/b" = "1.0.0"\n# c\n\n[build]\n',
  );
  expect(tomlWithDependency("[dependencies]\n'a/b' = '0.1.0'\n", "a/b", "1.0.0", false)).toBe(
    "[dependencies]\n'a/b' = \"1.0.0\"\n",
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
