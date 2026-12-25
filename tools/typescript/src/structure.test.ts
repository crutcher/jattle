import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { canonical, dump, readValue, structureAgree, structureAgreeBytes } from "../lib/structure.ts";
import { ROOT } from "../lib/toolkit.ts";

const d = (line: string) => {
  const n = readValue(line);
  return n === null ? null : dump(n);
};
const same = (a: string, b: string) => structureAgree(a, b) === null;

test("numbers: integers by value and kind, floats by their bits", () => {
  expect(d("42")).toBe("(int 42)");
  expect(d("-42")).toBe("(int -42)");
  expect(d("170141183460469231731687303715884105728")).toBe("(int 170141183460469231731687303715884105728)");
  expect(d("0x01")).toBe("(uint 8 1)");
  expect(d("0x0001")).toBe("(uint 16 1)");
  expect(d("0x00000001")).toBe("(uint 32 1)");
  expect(d("0x0000000000000001")).toBe("(uint 64 1)");
  expect(d("0x1")).toBe("(uint 8 1)");
  expect(d("0x123")).toBe("(uint 16 291)");
  expect(d("1.0")).toBe("(f64 3ff0000000000000)");
  expect(d("1.0e0")).toBe("(f64 3ff0000000000000)");
  expect(d("-0.0")).toBe("(f64 8000000000000000)");
  expect(d("5.0e-324")).toBe("(f64 0000000000000001)");
  expect(d("1.5f0")).toBe("(f32 3fc00000)");
  expect(d("1.0f-5")).toBe("(f32 3727c5ac)");
  expect(d("Inf")).toBe("(f64 7ff0000000000000)");
  expect(d("-Inf")).toBe("(f64 fff0000000000000)");
  expect(d("NaN")).toBe("(f64 7ff8000000000000)");
  expect(d("Inf32")).toBe("(f32 7f800000)");
  expect(d("NaN16")).toBe("(f16 7e00)");
  expect(d("true")).toBe("(bool true)");
  expect(d("nothing")).toBe("(nothing)");
  expect(d("missing")).toBe("(missing)");
});

test("strings, characters and symbols, with Julia's escapes", () => {
  expect(d('"abc"')).toBe("(str 616263)");
  expect(d('""')).toBe("(str -)");
  expect(d('"a\\nb\\t\\"q\\" \\\\ \\$x"')).toBe("(str 610a620922712220" + "5c20" + "2478)");
  expect(d('"\\xff\\0\\e"')).toBe("(str ff001b)");
  expect(d('"é \\u200b \\U1f600"')).toBe("(str c3a920e2808b20f09f9880)");
  expect(d("'a'")).toBe("(char 61)");
  expect(d("'\\''")).toBe("(char 27)");
  expect(d("'\\n'")).toBe("(char 0a)");
  expect(d(":a")).toBe("(sym a)");
  expect(d(":+")).toBe("(sym #2b)");
  expect(d(":(==)")).toBe("(sym #3d3d)");
  // One character: `'ab'` isn't Julia, and `''` neither.
  expect(d("'ab'")).toBeNull();
  expect(d("''")).toBeNull();
  expect(d("'\\x7f'")).toBe("(char 7f)");
  expect(d('Symbol("a b")')).toBe("(call (name Symbol) (str 612062))");
  // A bare `$` would interpolate: `show` never writes one, so the line isn't a value.
  expect(d('"a$b"')).toBeNull();
  expect(d('"open')).toBeNull();
});

test("tuples, named tuples, pairs and vectors", () => {
  expect(d("()")).toBe("(tuple)");
  expect(d("(1,)")).toBe("(tuple (int 1))");
  expect(d("(1, 2.0)")).toBe("(tuple (int 1) (f64 4000000000000000))");
  expect(d("(1)")).toBe("(int 1)");
  expect(d("(a = 1, b = \"x\")")).toBe("(tuple (kw (name a) (int 1)) (kw (name b) (str 78)))");
  expect(d("(a = 1,)")).toBe("(tuple (kw (name a) (int 1)))");
  expect(d("1 => 2")).toBe("(pair (int 1) (int 2))");
  expect(d("1 => 2 => 3")).toBe("(pair (int 1) (pair (int 2) (int 3)))");
  expect(d("(1 => 2) => 3")).toBe("(pair (pair (int 1) (int 2)) (int 3))");
  expect(d("[1, 2, 3]")).toBe("(vect (int 1) (int 2) (int 3))");
  expect(d("[]")).toBe("(vect)");
  expect(d("Int64[]")).toBe("(ref (name Int64))");
  expect(d('Any[1, "a"]')).toBe("(ref (name Any) (int 1) (str 61))");
  expect(d("[1, -2]")).toBe("(vect (int 1) (int -2))");
});

test("names, type expressions and calls", () => {
  expect(d("Int64")).toBe("(name Int64)");
  expect(d("Vector{Int64}")).toBe("(curly (name Vector) (name Int64))");
  expect(d("Dict{String,Int64}")).toBe(d("Dict{String, Int64}"));
  expect(d("Main.P")).toBe("(dot (name Main) (name P))");
  expect(d("P{Int64}(1, 2.0)")).toBe("(call (curly (name P) (name Int64)) (int 1) (f64 4000000000000000))");
  expect(d("Main.M.P(1)")).toBe("(call (dot (dot (name Main) (name M)) (name P)) (int 1))");
  expect(d('var"#1#2"()')).toBe("(call (name #23312332))");
  expect(d('Dict("a" => 1, "b" => 2)')).toBe("(call (name Dict) (pair (str 61) (int 1)) (pair (str 62) (int 2)))");
  expect(d("Set([1, 2])")).toBe("(call (name Set) (vect (int 1) (int 2)))");
  expect(d("Array{Int64, 2}")).toBe("(curly (name Array) (name Int64) (int 2))");
});

test("what isn't a value line is text", () => {
  // Spaces around a value make its line text; a sign is written against its number.
  for (const line of [" 1", "1 ", "- 1", "  [1, 2]"]) expect(readValue(line)).toBeNull();
  for (const line of ["hello world", "1 + 2", "[1 2; 3 4]", "1:3", "x = 1", "(a = 1)", "1.0.0", "12abc", "1e5", "-x", "f(1)(2)", "", "ERROR: boom", "a,b"]) {
    expect(readValue(line)).toBeNull();
  }
});

test("canonical: Dict, IdDict and Set are sorted; a vector, a tuple and a struct's fields are not", () => {
  const c = (line: string) => dump(canonical(readValue(line)!));
  expect(c('Dict("b" => 2, "a" => 1)')).toBe(c('Dict("a" => 1, "b" => 2)'));
  expect(c('Dict{String, Int64}("b" => 2, "a" => 1)')).toBe(c('Dict{String, Int64}("a" => 1, "b" => 2)'));
  expect(c("IdDict(:b => 2, :a => 1)")).toBe(c("IdDict(:a => 1, :b => 2)"));
  expect(c("Set([3, 1, 2])")).toBe(c("Set([1, 2, 3])"));
  expect(c("Set(Any[3, 1])")).toBe(c("Set(Any[1, 3])"));
  expect(c("Base.Set([3, 1])")).toBe(c("Base.Set([1, 3])"));
  // Nested: a vector of sets, and a dict whose values are dicts.
  expect(c("[Set([2, 1]), Set([4, 3])]")).toBe(c("[Set([1, 2]), Set([3, 4])]"));
  expect(c("Dict(1 => Dict(:y => 1, :x => 2), 0 => Dict())")).toBe(c("Dict(0 => Dict(), 1 => Dict(:x => 2, :y => 1))"));
  expect(c("[2, 1]")).not.toBe(c("[1, 2]"));
  expect(c("(2, 1)")).not.toBe(c("(1, 2)"));
  expect(c("P(2, 1)")).not.toBe(c("P(1, 2)"));
  expect(c("[Set([1, 2]), Set([3, 4])]")).not.toBe(c("[Set([3, 4]), Set([1, 2])]"));
});

test("the relation: a reordered Dict passes, a wrong value fails, a float one ulp off fails", () => {
  expect(same('ok\nDict("b" => 2, "a" => 1)\n', 'ok\nDict("a" => 1, "b" => 2)\n')).toBe(true);
  expect(structureAgree('ok\nDict("a" => 1, "b" => 2)\n', 'ok\nDict("a" => 1, "b" => 3)\n')).toBe(
    'line 2: the values differ: "Dict(\\"a\\" => 1, \\"b\\" => 2)" against "Dict(\\"a\\" => 1, \\"b\\" => 3)"',
  );
  // 0.1 + 0.2 and 0.3 are one float apart.
  expect(structureAgree("[0.30000000000000004]\n", "[0.3]\n")).toMatch(/^line 1: the values differ/);
  expect(same("[1.0]\n", "[1.0e0]\n")).toBe(true);
  expect(same("0x01\n", "1\n")).toBe(false);
  expect(same("1.0f0\n", "1.0\n")).toBe(false);
  expect(same('Dict{String,Int64}("a" => 1)\n', 'Dict{String, Int64}("a" => 1)\n')).toBe(true);
  expect(same("Set([1, 2])\n", "Set([2, 1])\n")).toBe(true);
  expect(same("Set([1, 2])\n", "Set([1, 2, 3])\n")).toBe(false);
});

test("the relation: other lines are bytes, and a value never agrees with text", () => {
  expect(same("ok\nhello world\n", "ok\nhello world\n")).toBe(true);
  expect(structureAgree("hello world\n", "hello  world\n")).toBe('line 1: expected "hello world", got "hello  world"');
  expect(structureAgree("[1, 2]\n", "[1 2]\n")).toMatch(/^line 1: expected a value, got text/);
  expect(structureAgree("1 + 2\n", "3\n")).toMatch(/^line 1: expected text, got a value/);
  expect(structureAgree("1\n2\n", "1\n")).toBe("line 2: fewer lines than expected");
  expect(structureAgree("1\n", "1\n2\n")).toBe("line 2: more lines than expected");
  expect(structureAgree("1\n", "1")).toBe("only the expectation ends with a newline");
  expect(same("", "")).toBe(true);
});

test("on bytes: UTF-8 is read as text, and anything else is compared byte for byte", () => {
  const latin1 = (s: string) => Buffer.from(s, "utf8").toString("latin1");
  expect(structureAgreeBytes(latin1('Dict("é" => 1, "a" => 2)\n'), latin1('Dict("a" => 2, "é" => 1)\n'))).toBeNull();
  expect(structureAgreeBytes("\xff\n", "\xff\n")).toBeNull();
  expect(structureAgreeBytes("Set([1, 2])\n\xff\n", "Set([2, 1])\n\xff\n")).toMatch(/isn't UTF-8/);
});

test("the cases file: the reader reads each line of its first part, and refuses each of its second", () => {
  // `compare.ts structure-check` holds the same lines to Julia's parser; this half needs no Julia.
  const lines = readFileSync(join(ROOT, "tests/conformance/structure_cases.txt"), "utf8").split("\n").slice(0, -1);
  const at = lines.indexOf("# Not values:");
  expect(at).toBeGreaterThan(50);
  expect(lines.length - at).toBeGreaterThan(40);
  lines.forEach((line, i) => {
    const want = i < at && !line.startsWith("#");
    expect([line, readValue(line) !== null]).toEqual([line, want]);
  });
});
