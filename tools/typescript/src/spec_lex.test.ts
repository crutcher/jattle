// Tests of tools/typescript/src/spec_lex.ts (#1819): the parts that need neither antt nor Julia. The
// comparisons themselves were checked against tools/python/spec_lex.py, byte for byte (#1819's PR).
import { expect, test } from "bun:test";
import { bidiTexts, fuzzTexts, main, named, primeAfterCloser, utf8Texts } from "./spec_lex.ts";

test("the random texts are the Python tool's, for the same seed", () => {
  // From tools/python/spec_lex.py's generators, run under CPython with these seeds.
  expect(fuzzTexts(3, 1)).toEqual([
    [125, 120, 58, 10],
    [64, 59, 100, 37, 60, 32, 40, 98, 37, 63, 102, 97, 64, 124, 62],
    [32, 42, 98, 98, 98, 100, 93, 97, 37, 60, 63, 98, 91, 62, 64, 40, 123, 62],
  ]);
  expect(utf8Texts(2, 1)).toEqual([
    [128, 240, 241, 160],
    [224, 65, 192],
  ]);
  expect(bidiTexts(1, 7)).toEqual([
    [226, 128, 170, 226, 129, 168, 10, 226, 128, 173, 226, 128, 174, 96, 96, 96, 226, 129, 167, 226, 129, 166, 35, 61, 226, 128, 173],
  ]);
  expect(fuzzTexts(2, 3, "xé∀")).toEqual([
    [226, 136, 128, 226, 136, 128, 120, 195, 169, 226, 136, 128, 195, 169, 226, 136, 128],
    [
      120, 226, 136, 128, 120, 195, 169, 195, 169, 226, 136, 128, 120, 120, 226, 136, 128, 195, 169, 226, 136, 128, 226, 136, 128, 195, 169, 195,
      169, 226, 136, 128, 120, 120, 226, 136, 128,
    ],
  ]);
  expect(fuzzTexts(1, 4, "hex:c0af41")).toEqual([[175, 192, 65, 175, 175, 192, 192]]);
});

test("tokens are named as Julia 1.14 names them", () => {
  // `+` alone is Julia's `+`; with a suffix, an `Operator` (its kind is the lexer's, its text the token's).
  const text = [...Buffer.from("x+1+ᵀ")];
  const tokens: [string, number, number][] = [["Identifier", 0, 1], ["Plus", 0, 1], ["Integer", 0, 1], ["Plus", 0, 4]];
  expect(named(text, tokens)).toEqual([
    ["Identifier", 1],
    ["+", 1],
    ["Integer", 1],
    ["Operator", 4],
  ]);
});

test("a ' right after a closing delimiter or a suffixed adjoint is found", () => {
  expect(primeAfterCloser([["\"", 1], ["String", 1], ["\"", 1], ["'", 1]])).toBe(3);
  expect(primeAfterCloser([["Identifier", 1], ["'", 1]])).toBe(null);
  const text = [...Buffer.from("x'ᵀ'")];
  expect(primeAfterCloser([["Identifier", 1], ["Operator", 4], ["'", 1]], text)).toBe(2);
});

test("no arguments is a usage error", () => {
  const error = console.error;
  const err: string[] = [];
  console.error = (s: string) => void err.push(s);
  try {
    expect(main([])).toBe(2);
  } finally {
    console.error = error;
  }
  expect(err[0]).toStartWith("usage: spec_lex.ts");
});
