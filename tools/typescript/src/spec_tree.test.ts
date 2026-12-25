// Tests of tools/typescript/src/spec_tree.ts (#1889): reading a .green file back, and the term antt
// evaluates. The check itself was compared with tools/python/spec_tree.py, byte for byte (#1889's PR).
import { expect, test } from "bun:test";
import { Exit } from "../lib/toolkit.ts";
import { postorder, term } from "./spec_tree.ts";

const GREEN = "call-i\t3\t3\n  Identifier\t1\n  +\t1\n  block\t1\t1\n    Integer\t1\n";

test("a .green file's nodes in postorder, with each node's descendants", () => {
  expect(postorder(GREEN)).toEqual([
    [true, 1, 0],
    [true, 1, 0],
    [true, 1, 0],
    [false, 1, 1],
    [false, 3, 4],
  ]);
  expect(postorder(GREEN.replaceAll("\n", "\r\n"))).toEqual(postorder(GREEN));
});

test("the term antt evaluates", () => {
  expect(term([[true, 1, 0], [false, 1, 1]])).toBe("[ n true 1 0, n false 1 1 ]");
});

test("a file that isn't one tree is an error", () => {
  expect(() => postorder("block\t2\t2\n  x\t1\n", "a.green")).toThrow(Exit);
  expect(() => postorder("x\t1\ny\t1\n", "a.green")).toThrow(Exit);
});
