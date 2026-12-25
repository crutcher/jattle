// Tests of tools/typescript/lib/merge3.ts: diff3 blocks resolved line by line (#1741), on the shapes the
// merge queue met on 2026-12-25 (#39, batches B18 to B23).
import { expect, test } from "bun:test";
import { hasMarkers, mergeWords, opcodes, resolveBlock, resolveText } from "../lib/merge3.ts";

const block = (o: string, b: string, t: string) =>
  `head\n<<<<<<< HEAD\n${o}||||||| base\n${b}=======\n${t}>>>>>>> theirs (x)\ntail\n`;

test("opcodes find the equal runs", () => {
  expect(opcodes(["a", "b", "c"], ["a", "x", "c"])).toEqual([["equal", 0, 1, 0, 1], ["replace", 1, 2, 1, 2], ["equal", 2, 3, 2, 3]]);
  expect(opcodes([], ["a"])).toEqual([["insert", 0, 0, 0, 1]]);
  expect(opcodes(["a"], [])).toEqual([["delete", 0, 1, 0, 0]]);
});

test("two edits to different stretches of one line both apply", () => {
  expect(mergeWords("a b c d", "a B c d", "a b c D")).toBe("a B c D");
  // a README row: ours appends a sentence, theirs inserts a clause in the middle
  expect(mergeWords("| x | one; two. |", "| x | one; two. Three. |", "| x | one; more; two. |")).toBe("| x | one; more; two. Three. |");
});

test("edits that touch the same stretch, or insert at one point, don't merge", () => {
  expect(mergeWords("a b c", "a X c", "a Y c")).toBeNull();
  expect(mergeWords("a b", "a b X", "a b Y")).toBeNull();
});

test("a line changed on one side takes that side", () => {
  const r = resolveText(block("one\nTWO\n", "one\ntwo\n", "ONE\ntwo\n"));
  expect(r.unresolved).toBe(0);
  expect(r.text).toBe("head\nONE\nTWO\ntail\n");
});

test("both sides only added: ours, then theirs", () => {
  const r = resolveText(block("gnorm 01\ngnorm 02\n", "", "subinner 03\n"));
  expect(r.text).toBe("head\ngnorm 01\ngnorm 02\nsubinner 03\ntail\n");
  expect(r.notes).toContain("both added (rowmerge)");
});

test("a line both changed, apart: word-merged; overlapping: left with its markers", () => {
  const merged = resolveText(block("x = [a, b, c, d]\n", "x = [a, b, c]\n", "x = [a, z, b, c]\n"));
  expect(merged.unresolved).toBe(0);
  expect(merged.text).toBe("head\nx = [a, z, b, c, d]\ntail\n");
  const left = block("x = 1\n", "x = 0\n", "x = 2\n");
  const r = resolveText(left);
  expect(r.unresolved).toBe(1);
  expect(r.text).toBe(left);
  expect(hasMarkers(r.text)).toBe(true);
});

test("theirs' edit to a line ours rewrote is never dropped (B20's GENERATORS line)", () => {
  // ours moved the hash generators to the end of the line; theirs added one among them
  const r = resolveText(block('  "a": 1, "b": 2, "h": 9,\n', '  "h": 9, "a": 1, "b": 2,\n', '  "h": 9, "s": 5, "a": 1, "b": 2,\n'));
  expect(r.unresolved).toBe(1);
});

test("deleted on one side and changed on the other is unresolved", () => {
  const r = resolveText(block("keep\n", "keep\nrow two\n", "keep\nrow two, edited\n"));
  expect(r.unresolved).toBe(1);
});

test("rows reordered on one side and edited on the other (B20's base README)", () => {
  const r = resolveText(block("| print | p |\n| hashing | h |\n", "| hashing | h |\n| print | p |\n", "| hashing | h, more |\n| print | p |\n"));
  expect(r.unresolved).toBe(0);
  expect(r.text).toBe("head\n| print | p |\n| hashing | h, more |\ntail\n");
});

test("lines both sides added past shared lines: ours, then theirs, a line in both kept twice (code)", () => {
  const r = resolveText(block("fn a() {\n    1\n}\n", "", "fn b() {\n    2\n}\n"));
  expect(r.text).toBe("head\nfn a() {\n    1\n}\nfn b() {\n    2\n}\ntail\n");
  const s = resolveText(block("| a |\n| x |\n", "| a |\n", "| a |\n| y |\n"));
  expect(s.text).toBe("head\n| a |\n| x |\n| y |\ntail\n");
});

test("theirs' added rows follow the row they followed", () => {
  const r = resolveText(block("| a | 1 |\n| b | 2 |\n", "| a | 1 |\n| b | 1 |\n", "| a | 1 |\n| new | 0 |\n| b | 1 |\n"));
  expect(r.text).toBe("head\n| a | 1 |\n| new | 0 |\n| b | 2 |\ntail\n");
});

test("a word merge that keeps a name one side renumbered away stays a conflict (B42's d-eq108)", () => {
  const base = ["grind (z.if-d-eq108.is, z.deref-d-eq108.v, way.in, tail)\n"];
  const ours = ["grind (z.if-d-eq108.is, z.deref-d-eq108.v, way.in, z.deref-n-d-eq108.v, tail)\n"];
  const theirs = ["grind (z.if-d-eq110.is, z.deref-d-eq110.v, way.in, tail)\n"];
  const r = resolveBlock(ours, base, theirs);
  expect(r.text).toBeNull();
  expect(r.notes[0]).toContain("which one side renamed away");
  expect(r.notes[0]).toContain("`eq108`");
  // A word merge with no such name still goes through.
  const plain = resolveBlock(["f(a, b, c)\n"], ["f(a, b)\n"], ["g(a, b)\n"]);
  expect(plain.text).toBe("g(a, b, c)\n");
});
