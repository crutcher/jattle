// Tests of tools/typescript/lib/julia_names.ts (#829), and that its tables are the Python copy's.
import { expect, test } from "bun:test";
import { spawnSync } from "node:child_process";
import { HEAD_NAMES, NAMES, OPERATOR, OWN_POINTS, OWN_PRECEDENCE, TEXT, juliaHeadName, juliaName, juliaPrecedence, juliaText, juliaTokenName } from "../lib/julia_names.ts";
import { ROOT } from "../lib/toolkit.ts";

const bytes = (s: string) => new TextEncoder().encode(s);

test("the tables are tests/conformance/lexer/julia_names.py's", () => {
  const dump = "import json, sys; sys.path.insert(0, 'tests/conformance/lexer'); import julia_names as j; " +
    "print(json.dumps([j.NAMES, j.TEXT, j.OPERATOR, j.OWN_PRECEDENCE, sorted(j.OWN_POINTS), j.HEAD_NAMES]))";
  const run = spawnSync("python3", ["-c", dump], { cwd: ROOT, encoding: "utf8" });
  expect(run.status).toBe(0);
  expect(JSON.parse(run.stdout)).toEqual([NAMES, TEXT, OPERATOR, OWN_PRECEDENCE, [...OWN_POINTS].sort((a, b) => a - b), HEAD_NAMES]);
});

test("names, texts and precedences", () => {
  expect(juliaName("KwFunction")).toBe("function");
  expect(juliaName("EqEq")).toBe("Operator");
  expect(juliaName("Comma")).toBe(",");
  expect(juliaName("Identifier")).toBe("Identifier");
  expect(juliaName("constructor")).toBe("constructor"); // not Object's
  expect(juliaText("EqEq")).toBe("==");
  expect(juliaPrecedence("EqEq")).toBe("PREC_COMPARISON");
  expect(juliaPrecedence("Plus")).toBe("PREC_PLUS");
  expect(juliaPrecedence("Comma")).toBe("");
  expect(juliaHeadName("StringLit")).toBe("string");
  expect(juliaHeadName("Call")).toBe("call");
  expect(juliaHeadName("toString")).toBe("tostring"); // not Object's
});

test("a token's name in Julia 1.14", () => {
  expect(juliaTokenName("UnicodeOperator", 0x2208, bytes("∈"))).toBe("∈");
  expect(juliaTokenName("UnicodeOperator", 0x2208, bytes("∈₁"))).toBe("Operator");
  expect(juliaTokenName("UnicodeOperator", 0x2295, bytes("⊕"))).toBe("Operator");
  expect(juliaTokenName("CompoundOp", 0, bytes("+%"))).toBe("+%");
  expect(juliaTokenName("CompoundOp", 0, bytes("+="))).toBe("Operator");
  expect(juliaTokenName("Plus", 0, bytes("+₁"))).toBe("Operator");
  expect(juliaTokenName("Plus", 0, bytes("+"))).toBe("+");
  expect(juliaTokenName("Identifier", 0, bytes("xy"))).toBe("Identifier");
});
