// Tests of tools/typescript/src/spec_parse.ts (#1820): the parts that need neither antt, the lexer nor
// Julia. The comparisons themselves were checked against tools/python/spec_parse.py, byte for byte
// (#1820's PR). The expected values here are the Python tool's.
import { expect, test } from "bun:test";
import { corpusFiles, diagnosticsOf, fuzzTexts, greenText, headName, type Node, untokenize } from "./spec_parse.ts";
import { ROOT } from "../lib/toolkit.ts";

test("the random texts are the Python tool's, for the same seed", () => {
  expect(fuzzTexts(3, 9)).toEqual(["√elseif)<:'a macro\n", '.+- "s"√1end=>\n', "finallylet->=>$2.0=<macro#c\n1e5for\n"]);
});

test("heads as antt prints them, named as Julia does", () => {
  expect(headName("Rattle.syntax.types.token-Kind.Colon")).toBe("colon");
  expect(headName("Token (UnicodeOperator 8901)")).toBe("⋅");
  expect(headName("Token Identifier")).toBe("Identifier");
  expect(headName("StringLit")).toBe("string");
  expect(headName("tree-Head.Call")).toBe("call");
});

test("untokenize's flags", () => {
  expect(untokenize("string", 1 | 256 | 512 | (2 << 3))).toBe("string-t-pre-s-r");
  expect(untokenize("ncat", 3 << 8)).toBe("ncat-3");
  expect(untokenize("call", 512 | (1 << 3))).toBe("call-i-,");
});

test("a green tree is written as green.jl writes it, a tombstone's children lifted to its parent", () => {
  const nodes: Node[] = [
    ["Token Identifier", 0, 1, 0, true],
    ["Token Plus", 0, 1, 0, true],
    ["Token Integer", 0, 1, 0, true],
    ["Tombstone", 0, 0, 0, false],
    ["Call", 8, 3, 4, false],
  ];
  expect(greenText(nodes, new TextEncoder().encode("x+1"))).toBe("call-i\t3\t3\n  Identifier\t1\n  +\t1\n  Integer\t1\n");
  expect(greenText([])).toBe("\n");
});

test("a .tree's diagnostics", () => {
  expect(diagnosticsOf("a\t1\nerror\t1\t2\tm\nwarning\t3\t4\tn\nerror\t1\t2")).toEqual([
    ["error", 1, 2, "m"],
    ["warning", 3, 4, "n"],
  ]);
});

test("the corpus is every .jl under tests/conformance/parse, sorted", () => {
  const files = corpusFiles(`${ROOT}/tests/conformance/parse`);
  expect(files.length).toBeGreaterThan(100);
  expect(files.every((f) => f.endsWith(".jl"))).toBe(true);
  expect([...files].sort()).toEqual(files);
});
