// Tests of tools/typescript/src/move_crates.ts: the Python tool's test cases, ported (#829), and which
// files a move rewrites.
import { expect, test } from "bun:test";
import { moved, relink, rename, rewritten, type Moves } from "./move_crates.ts";

const MOVES: Moves = new Map([
  ["crates/check", "crates/rattle/check"],
  ["crates/expect", "crates/rattle/expect"],
]);

test("paths and labels move, and others stay", () => {
  const text = 'deps = ["//crates/check", "//crates/nat:nat"]\nsee crates/check/README.md and crates/checker, tests/crates/check';
  const out = rename(text, ["check"], "rattle");
  expect(out).toContain('"//crates/rattle/check"');
  expect(out).toContain('"//crates/nat:nat"');
  expect(out).toContain("crates/rattle/check/README.md");
  expect(out).toContain("crates/checker");
  expect(out).toContain("tests/crates/check");
  expect(rename("run bazel-bin/crates/check/driver/x", ["check"], "rattle")).toBe("run bazel-bin/crates/rattle/check/driver/x");
});

test("a path at the text's end, and one after a Unicode letter, as Python's \\w sees it", () => {
  expect(rename("crates/check", ["check"], "rattle")).toBe("crates/rattle/check");
  expect(rename("écrates/check x", ["check"], "rattle")).toBe("écrates/check x");
  expect(rename("crates/check\u00a0x", ["check"], "rattle")).toBe("crates/rattle/check\u00a0x");
});

test("a moved file links to a flat crate and a moved one", () => {
  const text = "[nat](../nat) and [expect](../expect/README.md#use) and [web](https://x.y/z)";
  expect(relink(text, "crates/check/README.md", MOVES)).toBe("[nat](../../nat) and [expect](../expect/README.md#use) and [web](https://x.y/z)");
});

test("a flat file links to a moved crate", () => {
  expect(relink("[check](../check) [docs](../../docs/x.md)", "crates/nat/README.md", MOVES)).toBe("[check](../rattle/check) [docs](../../docs/x.md)");
});

test("the root README and a trailing slash", () => {
  expect(relink("[check](crates/check/) [nat](crates/nat)", "README.md", MOVES)).toBe("[check](crates/rattle/check/) [nat](crates/nat)");
});

test("a moved file links to docs", () => {
  expect(relink("[testing](../../docs/design/testing.md)", "crates/check/README.md", MOVES)).toBe("[testing](../../../docs/design/testing.md)");
});

test("a link to its own directory, and one out of the repository, stay", () => {
  expect(relink("[here](.) [out](../../../x)", "crates/nat/README.md", MOVES)).toBe("[here](.) [out](../../../x)");
  expect(relink("[me](.)", "crates/check/README.md", MOVES)).toBe("[me](.)");
});

test("moved paths", () => {
  expect(moved("crates/check/src/lib.rt", MOVES)).toBe("crates/rattle/check/src/lib.rt");
  expect(moved("crates/check", MOVES)).toBe("crates/rattle/check");
  expect(moved("crates/checker/x", MOVES)).toBe("crates/checker/x");
});

test("which files are rewritten: text kinds by suffix or name, not the Python tools' tests", () => {
  expect(rewritten("crates/x/README.md")).toBe(true);
  expect(rewritten("crates/x/BUILD.bazel")).toBe(true);
  expect(rewritten(".bazelignore")).toBe(true);
  expect(rewritten("tools/python/crate_dirs_test.py")).toBe(false);
  expect(rewritten("tools/python/crate_dirs.py")).toBe(true);
  expect(rewritten("tools/typescript/src/move_crates.ts")).toBe(false);
  expect(rewritten("docs/x.png")).toBe(false);
});
