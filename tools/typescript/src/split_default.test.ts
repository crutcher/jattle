// Tests of tools/typescript/src/split_default.ts: tools/python/split_default_test.py's cases, ported (#829), and one
// for a non-ASCII variable, which Python's `\w` matched and JavaScript's wouldn't without care.
import { expect, test } from "bun:test";
import { split, ShapeError } from "./split_default.ts";

const ONE_LINE = "x = elim w.in_default-r.is [ | inl d ↦ a d | inr (inl d) ↦ b d | inr (inr d) ↦ c d ] y";
const LINES = `  elim u.in_default.is [
    | inl d ↦ grind (d)
    | inr d ↦ grind (d, w)
  ]
`;

test("splits the last alternative on one line", () => {
  const [out, n] = split(ONE_LINE);
  expect(n).toBe(1);
  expect(out).toContain("| inr (inr (inl d)) ↦ c d | inr (inr (inr d)) ↦ c d ]");
  expect(out).toContain("| inr (inl d) ↦ b d");
});

test("keeps the layout of one per line", () => {
  const [out] = split(LINES);
  expect(out).toBe(`  elim u.in_default.is [
    | inl d ↦ grind (d)
    | inr (inl d) ↦ grind (d, w)
    | inr (inr d) ↦ grind (d, w)
  ]
`);
});

test("times adds as many", () => {
  const [out, n] = split(LINES, undefined, 2);
  expect(n).toBe(2);
  expect(out).toContain("| inr (inr (inl d)) ↦ grind (d, w)");
  expect(out).toContain("| inr (inr (inr d)) ↦ grind (d, w)");
});

test("name limits the lists", () => {
  const [out, n] = split(ONE_LINE + "\n" + LINES, "in_default-r");
  expect(n).toBe(1);
  expect(out).toContain("| inr d ↦ grind (d, w)");
});

test("another shape is an error", () => {
  expect(() => split("elim w.in_default.is [ | inl d ↦ a | inr (inl d) ↦ b ]")).toThrow(ShapeError);
});

test("a non-ASCII variable is a word, as in Python", () => {
  const [out, n] = split("elim w.in_default.is [ | inl δ ↦ a | inr δ ↦ b δ ]");
  expect(n).toBe(1);
  expect(out).toContain("| inr (inl δ) ↦ b δ | inr (inr δ) ↦ b δ ]");
});
