// Tests of tools/typescript/src/split_default_arms.ts: tools/python/split_default_arms_test.py's cases, ported
// (#829), and two for what Python's `\w` matched and JavaScript's wouldn't without care.
import { expect, test } from "bun:test";
import { insert, ShapeError, split, unicodeWords } from "./split_default_arms.ts";

test("one-line list", () => {
  const text = "x = elim w.in_default-v.is [ | inl a ↦ f a | inr (inl b) ↦ g b | inr (inr c) ↦ h c ] refl";
  const [out, n] = split(text);
  expect(n).toBe(1);
  expect(out).toBe(
    "x = elim w.in_default-v.is [ | inl a ↦ f a | inr (inl b) ↦ g b" +
      " | inr (inr (inl c)) ↦ h c | inr (inr (inr c)) ↦ h c ] refl",
  );
});

test("layout kept across lines", () => {
  const text = "elim k.in_default.is [\n    | inl a ↦ f a\n    | inr c ↦ (h c)\n  ]";
  const [out, n] = split(text);
  expect(n).toBe(1);
  expect(out).toBe("elim k.in_default.is [\n    | inl a ↦ f a\n    | inr (inl c) ↦ (h c)\n    | inr (inr c) ↦ (h c)\n  ]");
});

test("nested brackets, and other elims untouched", () => {
  const text = "elim e.branch [ | inl a ↦ a | inr b ↦ b ] ; elim q.in_default-r.is [ | inl a ↦ [a] | inr c ↦ (c, [c]) ]";
  const [out, n] = split(text);
  expect(n).toBe(1);
  expect(out.startsWith("elim e.branch [ | inl a ↦ a | inr b ↦ b ] ;")).toBe(true);
  expect(out.endsWith("| inr (inl c) ↦ (c, [c]) | inr (inr c) ↦ (c, [c]) ]")).toBe(true);
});

test("pattern narrows", () => {
  const text = "elim a.in_default-x.is [ | inr c ↦ c ] elim b.in_default-r.is [ | inr c ↦ c ]";
  const [out, n] = split(text, String.raw`b\.in_default-r\.is`);
  expect(n).toBe(1);
  expect(out).toContain("elim a.in_default-x.is [ | inr c ↦ c ]");
});

test("lines narrow", () => {
  const text = "elim u.in_default.is [ | inr c ↦ c ]\nelim u.in_default.is [ | inr c ↦ c ]";
  const [out, n] = split(text, undefined, new Set([2]));
  expect(n).toBe(1);
  expect(out.split("\n")[0]).toBe("elim u.in_default.is [ | inr c ↦ c ]");
});

test("insert shifts the later alternatives", () => {
  const text = "elim k.match-r.branch [\n    | inl w ↦ a\n    | inr (inl w) ↦ b\n    | inr (inr w) ↦ c\n  ]";
  const [out, n] = insert(text, new Set([1]), 1);
  expect(n).toBe(1);
  expect(out).toBe(
    "elim k.match-r.branch [\n    | inl w ↦ a\n    | inr (inl w) ↦ grind\n" +
      "    | inr (inr (inl w)) ↦ b\n    | inr (inr (inr w)) ↦ c\n  ]",
  );
});

test("an unexpected last alternative is refused", () => {
  expect(() => split("elim a.in_default.is [ | inl a ↦ a ]")).toThrow(ShapeError);
});

test("a non-ASCII variable and fact are words, as in Python", () => {
  const [out, n] = split("elim wδ.in_default-δ.is [ | inl δ ↦ a | inr δ ↦ b δ ]");
  expect(n).toBe(1);
  expect(out).toContain("| inr (inl δ) ↦ b δ | inr (inr δ) ↦ b δ ]");
});

test("a pattern's \\w is Python's, inside a class or out", () => {
  expect(unicodeWords(String.raw`[\w.]+\.\w`)).toBe(String.raw`[\p{L}\p{N}_.]+\.[\p{L}\p{N}_]`);
  const [, n] = split("elim é.in_default.is [ | inr c ↦ c ]", String.raw`\w\.in_default\.is`);
  expect(n).toBe(1);
});
