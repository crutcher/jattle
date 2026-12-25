// Tests of tools/typescript/lib/repo.ts (#1208): which files count, what a crate is, and test modules.
import { expect, test } from "bun:test";
import { existsSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { crateList, crates, isTracked, modulePath, parseBuild, read, testModules, tracked } from "../lib/repo.ts";
import { ROOT } from "../lib/toolkit.ts";

test("parseBuild reads the rule's name and its deps, without its own package or test deps", () => {
  const text = `rattle_library(
    name = "dispatch",
    test_deps = ["//crates/rattle/expect"],
    deps = ["//crates/verne/types", "//crates/verne/dispatch:x", "//crates/verne/types/testing:types_testing"],
)`;
  expect(parseBuild("crates/verne/dispatch", text)).toEqual({ name: "dispatch", deps: ["crates/verne/types", "crates/verne/types/testing"] });
  expect(parseBuild("crates/x", 'sh_test(name = "x")')).toBeNull();
});

test("a crate is a package with a rattle rule and tracked files under src/", () => {
  const builds = ["crates/a/BUILD.bazel", "crates/a/laws/BUILD.bazel", "crates/b/BUILD.bazel", "crates/c/BUILD.bazel", "BUILD.bazel"];
  const text: Record<string, string> = {
    "crates/a/BUILD.bazel": 'rattle_library(name = "a", deps = ["//crates/b"])',
    "crates/a/laws/BUILD.bazel": 'rattle_library(name = "laws")',
    "crates/b/BUILD.bazel": 'rattle_binary(name = "b_unproved")',
    "crates/c/BUILD.bazel": 'sh_test(name = "c")',
    "BUILD.bazel": "",
  };
  const rt = ["crates/a/src/lib.rt", "crates/a/src/x/mod.rt", "crates/a/laws/src/lib.rt", "crates/c/src/lib.rt", "crates/b/tests/t.rt"];
  const found = crateList(builds, rt, (p) => text[p] ?? "");
  // b has no tracked file under src/ (its only one is in tests/), and c has no rattle rule.
  expect(found.map((c) => [c.pkg, c.name, c.deps, c.files])).toEqual([
    ["crates/a", "a", ["crates/b"], ["crates/a/src/lib.rt", "crates/a/src/x/mod.rt"]],
    ["crates/a/laws", "laws", [], ["crates/a/laws/src/lib.rt"]],
  ]);
});

test("test modules, by module path", () => {
  const files: Record<string, string> = {
    "crates/a/src/lib.rt": "#[cfg(test)]\nmod tests;\n",
    "crates/a/src/layout/mod.rt": "#[cfg(test)] pub mod tests {}\n#[cfg(test)]\nmod more {}\n",
    "crates/a/src/plain.rt": "mod tests {}\n",
  };
  expect(modulePath("crates/a", "crates/a/src/layout/mod.rt")).toEqual(["layout"]);
  expect(testModules({ pkg: "crates/a", files: Object.keys(files) }, (p) => files[p] ?? "")).toEqual(new Set(["tests", "layout::tests", "layout::more"]));
});

test("only tracked files count: an untracked one in a crate's src/ is left out", () => {
  // facts: a crate of lemmas, which no other test reads.
  const facts = crates().find((c) => c.name === "facts" && c.pkg.startsWith("crates/"));
  expect(facts).toBeDefined();
  const scratch = join(ROOT, facts?.pkg ?? "", "src", "zz_untracked_repo_test.rt");
  expect(existsSync(scratch)).toBe(false);
  mkdirSync(join(ROOT, facts?.pkg ?? "", "src"), { recursive: true });
  writeFileSync(scratch, "#[cfg(test)]\nmod ghost {}\n");
  try {
    const rel = scratch.slice(ROOT.length + 1);
    expect(isTracked(rel)).toBe(false);
    expect(tracked("*.rt")).not.toContain(rel);
    // Found afresh, not from crates()'s cache: the file is there, and still doesn't count.
    const now = crateList(tracked("*BUILD.bazel"), tracked("*.rt"), read).find((c) => c.pkg === facts?.pkg);
    expect(now?.files).not.toContain(rel);
    expect(testModules(now ?? { pkg: "", files: [] })).not.toContain("zz_untracked_repo_test::ghost");
  } finally {
    rmSync(scratch);
  }
});

test("the repository's crates have their files, and tracked paths are relative to the root", () => {
  for (const c of crates()) expect(c.files.every((f) => f.startsWith(`${c.pkg}/src/`) && f.endsWith(".rt"))).toBe(true);
  expect(tracked("tools/typescript/package.json")).toEqual(["tools/typescript/package.json"]);
});
