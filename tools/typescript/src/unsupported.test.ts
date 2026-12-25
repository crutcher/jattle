// Tests of tools/typescript/src/unsupported.ts (#1784).
import { expect, test } from "bun:test";
import { liftedBy, stale, tally } from "./unsupported.ts";

test("a header's `Lifted by:` line gives its issues; none is null", () => {
  expect(liftedBy("# A gap (#740).\n# Lifted by: #1104\nprintln(1)\n")).toEqual([1104]);
  expect(liftedBy("# Lifted by: #29, #1637\n")).toEqual([29, 1637]);
  expect(liftedBy("# A gap (#740).\nprintln(1)\n")).toBeNull();
  expect(liftedBy("# Lifted by:\n")).toEqual([]);
});

test("the tally lists each issue's programs, in issue order", () => {
  const ps = new Map<string, number[] | null>([["b.jl", [940]], ["a.jl", [793, 940]], ["c.jl", null]]);
  expect([...tally(ps)]).toEqual([[793, ["a.jl"]], [940, ["b.jl", "a.jl"]]]);
});

test("a program is stale when every issue it cites has closed", () => {
  const ps = new Map<string, number[] | null>([["a.jl", [1, 2]], ["b.jl", [1]], ["c.jl", [3]], ["d.jl", null]]);
  const st = new Map([[1, "CLOSED"], [2, "OPEN"], [3, "OPEN"]]);
  expect(stale(ps, st)).toEqual([["b.jl", [1]]]);
});
