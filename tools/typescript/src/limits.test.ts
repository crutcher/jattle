// Tests of tools/typescript/src/limits.ts (#950).
import { expect, test } from "bun:test";
import { problems, rows } from "./limits.ts";

const ok = '  ("", allocations),\n  ("tests", unrestricted),\n  ("layout::tests", unrestricted),';

test("rows reads a table", () => {
  expect(rows(ok)).toEqual([
    { path: "", allowance: "allocations" },
    { path: "tests", allowance: "unrestricted" },
    { path: "layout::tests", allowance: "unrestricted" },
  ]);
});

test("a bounded crate row and unrestricted test modules are fine", () => {
  expect(problems("crates/x", ok, "pub mod Allows\n", new Set(["tests", "layout::tests"]))).toEqual([]);
});

test("a missing table, an unlisted module, an unbounded crate row, an unrestricted function", () => {
  expect(problems("crates/x", null, null)[0]).toContain("no specs/Allows.antt");
  expect(problems("crates/x", ok, "pub mod Lemmas\n")[0]).toContain("doesn't list Allows");
  expect(problems("crates/x", '  ("", unrestricted),', "pub mod Allows\n")[0]).toContain("not a bound");
  expect(problems("crates/x", '  ("", allocations),\n  ("parse", unrestricted),', "pub mod Allows\n")[0]).toContain("no host");
});

test("a host named in HOSTS may be unrestricted", () => {
  expect(problems("crates/verne/cli", '  ("", allocations),\n  ("interpret_deep", unrestricted),', "pub mod Allows\n")).toEqual([]);
});
