// Tests of tools/typescript/src/bench.ts (#121).
import { expect, test } from "bun:test";
import { cells, manyFunctions, median, options, table, titles } from "./bench.ts";

test("the median is the middle time, or the mean of the middle two", () => {
  expect(median([3, 1, 2])).toBe(2);
  expect(median([10, 1, 2, 4])).toBe(3);
});

test("a time is compared with the first one, not with the one before", () => {
  expect(cells([6, 3, 2])).toEqual(["6.00 s", "3.00 s (2.0×)", "2.00 s (3.0×)"]);
  expect(cells([1, 2])).toEqual(["1.00 s", "2.00 s (0.5×)"]);
});

test("many_functions defines each function once and calls another", () => {
  const p = manyFunctions(3, 20);
  expect(p.match(/^k\d\(x\) = x$/gm)).toEqual(["k0(x) = x", "k1(x) = x", "k2(x) = x"]);
  expect(p).toContain("s += h(i)");
  expect(p).toEndWith("println(f(20))\n");
});

test("a column is titled by its file's name, unless two share it", () => {
  expect(titles(["/a/before", "b/verne"])).toEqual(["before", "verne"]);
  expect(titles(["a/verne", "b/verne", "c/new"])).toEqual(["a/verne", "b/verne", "new"]);
});

test("the options, in any order", () => {
  expect(options(["a", "--runs", "3", "b", "--julia", "--only", "fib"])).toEqual({ binaries: ["a", "b"], runs: 3, only: "fib", julia: true });
});

test("what the options refuse", () => {
  expect(options([])).toContain("at least one");
  expect(options(["a", "--runs", "0"])).toContain("--runs");
  expect(options(["a", "--runs"])).toContain("--runs");
  expect(options(["a", "--only"])).toContain("--only");
  expect(options(["a", "--fast"])).toContain("--fast");
});

test("the table is Markdown", () => {
  expect(table(["a", "b"], [["1", "2"]])).toBe("| a | b |\n| --- | --- |\n| 1 | 2 |");
});
