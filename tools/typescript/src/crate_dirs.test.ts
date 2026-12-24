// Tests of tools/typescript/lib/crate_dirs.ts: tools/python/crate_dirs_test.py's TopLevelTest, ported (#829).
// The check that no tool writes a crate's path stays in crate_dirs_test.py while the Python tools do.
import { expect, test } from "bun:test";
import { existsSync } from "node:fs";
import { join } from "node:path";
import { crateDirs, label, topLevel } from "../lib/crate_dirs.ts";
import { ROOT } from "../lib/toolkit.ts";

test("flat and grouped layouts", () => {
  expect(topLevel(["crates/nat", "crates/nat/laws", "tests/driver"])).toEqual(new Map([["nat", "crates/nat"]]));
  const grouped = topLevel(["crates/math/nat", "crates/math/nat/testing", "crates/verne/eval", "crates/verne/eval/driver"]);
  expect(grouped).toEqual(new Map([["nat", "crates/math/nat"], ["eval", "crates/verne/eval"]]));
});

test("two crates of one name are refused", () => {
  expect(() => topLevel(["crates/math/nat", "crates/util/nat"])).toThrow("two crates named nat");
});

test("every crate of the repository is found", () => {
  const dirs = crateDirs();
  for (const name of ["nat", "lexer", "eval", "cli", "check", "normalize"]) {
    const dir = dirs.get(name);
    expect(dir).toBeDefined();
    expect(existsSync(join(ROOT, dir ?? "", "src"))).toBe(true);
  }
  expect(label("nat")).toBe(`//${dirs.get("nat")}:nat`);
  expect(label("nat", "nat.dev")).toBe(`//${dirs.get("nat")}:nat.dev`);
});
