// Tests of tools/typescript/src/adr_refs.ts.
import { expect, test } from "bun:test";
import { stale } from "./adr_refs.ts";

const have = new Set(["tools/typescript/src/check_names.ts", "crates/verne/base"]);
const exists = (p: string) => have.has(p);

test("a reference to existing machinery passes", () => {
  expect(stale("a.md", "`tools/typescript/src/check_names.ts`, in presubmit; `crates/verne/base`.", exists)).toEqual([]);
});

test("a reference to a moved tool is found, with its line", () => {
  expect(stale("a.md", "ok\n- `tools/python/check_names.py`, in presubmit", exists)).toEqual(["a.md:2: tools/python/check_names.py"]);
});

test("patterns and placeholders aren't paths", () => {
  expect(stale("a.md", "`crates/GROUP/NAME/testing`, `tools/*.py`, `crates/NAME/src`", exists)).toEqual([]);
});
