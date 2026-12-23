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
  writeFileSync(join(root, "den-workspace.toml"), `${HEAD}[members]\n${members}${extra}`);
  return new Workspace(join(root, "den-workspace.toml"));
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
