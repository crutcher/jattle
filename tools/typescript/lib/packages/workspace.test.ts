import { afterEach, beforeEach, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

import { ManifestError } from "./manifest.ts";
import { readmeTitle, Workspace } from "./workspace.ts";

const HEAD = `[workspace]\nscope = "acme"\nversion = "0.1.0"\nlicense = "MIT"\nrattle = "${"a".repeat(40)}"\n`;

let root: string;
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), "workspace-"));
});
afterEach(() => rmSync(root, { recursive: true, force: true }));

function crate(name: string, deps = "[]", more = "", build?: string): void {
  const folder = join(root, "crates", name);
  mkdirSync(join(folder, "src"), { recursive: true });
  writeFileSync(join(folder, "src/lib.rt"), "fn f() {}\n");
  writeFileSync(join(folder, "README.md"), `# ${name}: the \`${name}\` crate\n`);
  writeFileSync(join(folder, "BUILD.bazel"), build ?? `rattle_library(name = "${name}", deps = ${deps}, ${more})\n`);
}

function workspace(names: string[], extra = ""): Workspace {
  const members = names.map((n) => `${n} = "crates/${n}"\n`).join("");
  writeFileSync(join(root, "maston-workspace.toml"), `${HEAD}[members]\n${members}${extra}`);
  return new Workspace(join(root, "maston-workspace.toml"));
}

test("manifests in order", () => {
  crate("top", '["//crates/base:base", "@rattle//library/std"]', 'test_deps = ["//crates/help"]');
  crate("base");
  crate("help");
  const ws = workspace(["top", "base", "help"], '[details.base]\nversion = "0.3.0"\n');
  expect(ws.inOrder()).toEqual(["base", "help", "top"]);
  const top = ws.manifest("top");
  expect(top.dependencies).toEqual({ "acme/base": "0.3.0" });
  expect(top.testDependencies).toEqual({ "acme/help": "0.1.0" });
  expect(top.std).toBe(true);
  expect(ws.manifest("base").std).toBe(false);
  expect(top.description).toBe("The top crate");
});

test("refuses outsiders, cycles and computed rules", () => {
  crate("a", '["//crates/b"]');
  crate("b", '["//crates/a"]');
  crate("c", '["//elsewhere:x"]');
  crate("d", "SOME_DEPS");
  crate("e", "[]", 'srcs = ["x"]');
  const ws = workspace(["a", "b", "c", "d", "e"]);
  expect(() => ws.inOrder()).toThrow("depend on each other");
  for (const name of ["c", "d", "e"]) expect(() => ws.manifest(name)).toThrow(ManifestError);
});

test("reads literals, and skips the rest of the file", () => {
  crate("a", "[]", "", `
# rattle_library(name = "a", srcs = X) (
load("@rattle//bazel:rules.bzl", "rattle_library")
NOTE = """ ) rattle_library( ] """ + ')' + "\\" [ {"
genrule(name = "g", cmd = "echo ) # (", outs = [x % 2 for x in range(3)])
rattle_library(name = "other", threads = -1,)
rattle_library(
    name = 'a',  # ) ] }
    visibility = ["//visibility:public"],
    deps = [
        "@rattle//library/std",
    ],
    const_eval = True,
    large = False,
    needs_type_depth = 0x3,
    unproved = [r"x", "y\\x41"],
)
`);
  const m = workspace(["a"]).manifest("a");
  expect(m.build).toEqual({ const_eval: true, large: false, needs_type_depth: 3, unproved: ["x", "yA"] });
  expect(m.std).toBe(true);
});

test.each([
  "deps = DEPS", 'deps = ["x"] + Y', "deps = glob([])", 'deps = "a" "b"', 'deps = ("x",)', "threads = 2.0",
  "threads = 01", "const_eval = None", 'axioms = {"a": "b"}', '"positional"', "**KWARGS", 'name = "a"',
  'axioms = [f"x"]', "large = [x for x in []]", "large = True large = True",
])("refuses %s in the call, naming the file", (argument) => {
  crate("a", "[]", "", `rattle_library(name = "a", ${argument})\n`);
  const ws = workspace(["a"]);
  expect(() => ws.manifest("a")).toThrow(ManifestError);
});

test("an unreadable or missing rule names the file", () => {
  crate("a", "[]", "", 'x = "\n');
  crate("b", "[]", "", "rattle_library(name = 'other')\n");
  crate("c", "[]", "", "rattle_library(name = 'c',\n");
  const ws = workspace(["a", "b", "c"]);
  for (const name of ["a", "b", "c"]) expect(() => ws.manifest(name)).toThrow("BUILD.bazel");
});

test("missing settings and an empty README", () => {
  writeFileSync(join(root, "w.toml"), '[workspace]\nscope = "a"\n[members]\n');
  expect(() => new Workspace(join(root, "w.toml"))).toThrow("needs license, rattle, version");
  writeFileSync(join(root, "README.md"), "");
  expect(readmeTitle(root)).toBe("");
});

// AnTT libraries.

/** A member of [theories], at theories/NAME, with this project file. */
function library(name: string, project: object): void {
  const folder = join(root, "theories", name);
  mkdirSync(join(folder, "src"), { recursive: true });
  writeFileSync(join(folder, "antt-project.json"), JSON.stringify(project));
}

function mixed(crates: string[], theories: string[]): Workspace {
  const lines = (names: string[], dir: string) => names.map((n) => `${n} = "${dir}/${n}"\n`).join("");
  writeFileSync(join(root, "maston-workspace.toml"), `${HEAD}[members]\n${lines(crates, "crates")}[theories]\n${lines(theories, "theories")}`);
  return new Workspace(join(root, "maston-workspace.toml"));
}

// AnTT's own, beside the members, as the mounts name them.
const STD = "../../antt/lib";

test("a theory's manifest comes from antt-project.json", () => {
  library("numbers", { name: "acme_numbers", mounts: { std: STD } });
  library("six", {
    name: "acme_six",
    mounts: { acme_numbers: "../numbers", reals_classical: "../../antt/lib/reals-classical", std: STD, text: "../../antt/lib/native-text" },
    "native-extensions": ["string", "nat", "char"],
    axioms: ["Prim.Axiom.lem"],
    edition: "1",
  });
  const ws = mixed([], ["six", "numbers"]);
  expect([...ws.theories]).toEqual(["six", "numbers"]);
  expect(ws.inOrder()).toEqual(["numbers", "six"]);
  const six = ws.manifest("six");
  expect(six).toMatchObject({
    name: "acme/six",
    kind: "theory",
    antt: ["std", "text", "reals_classical"],
    theories: { "acme/numbers": "0.1.0" },
    build: { axioms: ["Prim.Axiom.lem"] },
    description: "The six library of acme",
  });
  expect(ws.manifest("numbers")).toMatchObject({ antt: ["std"], theories: {}, build: {} });
});

test.each([
  ["a member under another name", { mounts: { numbers: "../numbers" } }, "neither AnTT's nor a member"],
  ["a folder that is no member", { mounts: { other: "../other" } }, "neither AnTT's nor a member"],
  ["an unknown mount of AnTT's", { mounts: { prelude: "../../antt/lib" } }, "neither AnTT's nor a member"],
  ["AnTT's name on another folder", { mounts: { std: "../../antt/lib/native" } }, "neither AnTT's nor a member"],
  ["a mount that is no string", { mounts: { std: 1 } }, "has to be a string"],
  ["another name", { name: "six" }, "has to be named acme_six"],
  ["other extensions", { "native-extensions": ["list"] }, "native extensions"],
  ["another key", { flags: [] }, "can't package yet"],
  ["another edition", { edition: "2" }, "can't package yet"],
  ["an axiom with no `.`", { axioms: ["lem"] }, "whole names"],
  ["itself", { mounts: { acme_six: "." } }, "itself"],
])("refuses a project with %s", (_, change, message) => {
  library("numbers", { name: "acme_numbers" });
  library("six", { name: "acme_six", ...change });
  const ws = mixed([], ["six", "numbers"]);
  expect(() => ws.manifest("six")).toThrow(ManifestError);
  expect(() => ws.manifest("six")).toThrow(message);
});

test("refuses a project file that doesn't parse, and a name that is both", () => {
  library("six", {});
  writeFileSync(join(root, "theories/six/antt-project.json"), "{");
  expect(() => mixed([], ["six"]).manifest("six")).toThrow("doesn't parse");
  expect(() => mixed(["six"], ["six"])).toThrow("both a member and a theory");
});

const logic = (libraries: string, more = "") =>
  `rattle_logic(name = "logic", libraries = ${libraries}${more})\nrattle_library(name = "a", deps = [], logic = ":logic")\n`;

test("a crate's logic gives its theories", () => {
  library("six", { name: "acme_six" });
  crate("a", "[]", "", logic('{"//theories/six": "acme_six"}'));
  const ws = mixed(["a"], ["six"]);
  expect(ws.manifest("a")).toMatchObject({ kind: "library", theories: { "acme/six": "0.1.0" }, build: {}, std: false });
  expect(ws.inOrder()).toEqual(["six", "a"]);
});

test.each([
  ["another name", logic('{"//theories/six": "six"}'), "has to be named acme_six"],
  ["a library that is no member", logic('{"//elsewhere:x": "x"}'), "isn't a member"],
  ["a base", logic('{"//theories/six": "acme_six"}', ', base = "x"'), "and no base"],
  ["no libraries", logic("[]"), "has to list its libraries"],
  ["a logic of another package", 'rattle_library(name = "a", logic = "//x:logic")\n', "can't be packaged"],
  ["a logic that isn't there", 'rattle_library(name = "a", logic = ":logic")\n', "no rattle_logic named logic"],
])("refuses a logic with %s", (_, build, message) => {
  library("six", { name: "acme_six" });
  crate("a", "[]", "", build);
  const ws = mixed(["a"], ["six"]);
  expect(() => ws.manifest("a")).toThrow(ManifestError);
  expect(() => ws.manifest("a")).toThrow(message);
});

// `libraries` takes any member's label, so a crate becomes a theory of another crate.
test("refuses a logic whose library is a crate", () => {
  crate("b");
  crate("a", "[]", "", logic('{"//crates/b": "acme_b"}'));
  expect(() => workspace(["a", "b"]).manifest("a")).toThrow(ManifestError);
});
