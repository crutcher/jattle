// Tests of tools/typescript/src/group_check.ts: tools/python/group_check_test.py's cases, ported (#829), a
// seeded failure of each rule on a scratch tree, and the repository itself.
import { expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { crateDirs } from "../lib/crate_dirs.ts";
import { ROOT } from "../lib/toolkit.ts";
import { dependencies, EXCEPTIONS, exceptions, groups, mentions, orderBreaks, problems } from "./group_check.ts";

const README = "# crates\n\n## rattle\n\n| [check](check) | x |\n\n## math\n\n| [nat](nat) | x |\n\n## verne\n\n| [eval](eval/) | x |\n";
const k = (a: string, b: string) => `${a}\u0000${b}`;

test("groups come from the README while flat and from the path once grouped", () => {
  const dirs = new Map([["check", "crates/rattle/check"], ["nat", "crates/math/nat"], ["eval", "crates/eval"], ["lost", "crates/lost"]]);
  expect(groups(dirs, README)).toEqual(new Map([["check", "rattle"], ["nat", "math"], ["eval", "verne"]]));
});

test("a dependency on a later group breaks the order", () => {
  const g = new Map([["check", "rattle"], ["nat", "math"], ["eval", "verne"]]);
  expect(orderBreaks(new Map([["nat", new Set(["check"])], ["eval", new Set(["nat"])], ["check", new Set()]]), g)).toEqual([]);
  expect(orderBreaks(new Map([["check", new Set(["nat"])], ["nat", new Set(["eval"])], ["eval", new Set()]]), g)).toEqual([
    ["check", "nat"],
    ["nat", "eval"],
  ]);
});

test("unlisted breaks fail, and listed ones that no longer break fail", () => {
  const dirs = new Map([["check", "crates/rattle/check"], ["nat", "crates/nat"], ["eval", "crates/eval"]]);
  const listed: [Set<string>, Set<string>] = [new Set([k("nat", "eval"), k("check", "nat")]), new Set([k("nat", "src/lib.rt"), k("check", "README.md")])];
  const found = problems(dirs, README, new Map([["nat", new Set(["eval"])], ["check", new Set()], ["eval", new Set()]]), [
    ["nat", "src/lib.rt"],
    ["nat", "specs/Lib.antt"],
  ], listed);
  expect(found).toContain("exception `dep check nat` no longer breaks the order: remove it");
  expect(found).toContain("nat/specs/Lib.antt: a math crate's file mentions Julia or Verne");
  expect(found).toContain("exception `generic check README.md` no longer mentions Julia or Verne: remove it");
  expect(found.length).toBe(3);
});

test("a crate in no group fails", () => {
  expect(problems(new Map([["lost", "crates/lost"]]), README, new Map([["lost", new Set()]]), [], [new Set(), new Set()])).toEqual([
    "lost: no group (crates/README.md lists it under none)",
  ]);
});

test("the exceptions file is read", () => {
  const [deps, generic] = exceptions("# x\ndep a b # why\ngeneric nat src/lib.rt # why\n\n");
  expect([deps, generic]).toEqual([new Set([k("a", "b")]), new Set([k("nat", "src/lib.rt")])]);
  expect(() => exceptions("dep a\n")).toThrow("group_check_exceptions.txt: can't read 'dep a'");
});

test("each rule's seeded failure is found on files", () => {
  const root = mkdtempSync(join(tmpdir(), "group_check-"));
  try {
    const dirs = new Map([["nat", "crates/math/nat"], ["eval", "crates/verne/eval"]]);
    for (const p of ["crates/math/nat/src", "crates/math/nat/laws", "crates/verne/eval"]) mkdirSync(join(root, p), { recursive: true });
    writeFileSync(join(root, "crates/math/nat/laws/BUILD.bazel"), 'deps = ["//crates/verne/eval:eval", "//crates/math/nat"]');
    writeFileSync(join(root, "crates/math/nat/src/lib.rt"), "// as Julia does");
    writeFileSync(join(root, "crates/math/nat/src/notes.txt"), "Julia");
    writeFileSync(join(root, "crates/math/nat/README.md"), "Julian, juliaset, éVerne");
    writeFileSync(join(root, "crates/verne/eval/BUILD.bazel"), 'deps = ["//crates/math/nat:nat"]');
    const deps = dependencies(dirs, root);
    expect(deps).toEqual(new Map([["nat", new Set(["eval"])], ["eval", new Set(["nat"])]]));
    const g = groups(dirs, "");
    // A label names the verne group, so a BUILD file that depends on it mentions Verne too.
    expect(mentions(dirs, g, root)).toEqual([["nat", "laws/BUILD.bazel"], ["nat", "src/lib.rt"]]);
    expect(problems(dirs, "", deps, mentions(dirs, g, root), [new Set(), new Set()])).toEqual([
      "nat (math) depends on eval (verne), a later group",
      "nat/laws/BUILD.bazel: a math crate's file mentions Julia or Verne",
      "nat/src/lib.rt: a math crate's file mentions Julia or Verne",
    ]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("the repository keeps the rules", () => {
  const dirs = crateDirs();
  const readme = readFileSync(join(ROOT, "crates/README.md"), "utf8");
  const g = groups(dirs, readme);
  expect(problems(dirs, readme, dependencies(dirs), mentions(dirs, g), exceptions(readFileSync(EXCEPTIONS, "utf8")))).toEqual([]);
});
