// Tests of tools/typescript/src/classes.ts (ported from tools/python/classes.py, #829). The run against
// Julia is compared with the Python tool's in the port's commit; these cover what needs no Julia.
import { expect, test } from "bun:test";
import { anttString, cname, feed, generate, juliaString, ranges } from "./classes.ts";

test("ranges merge consecutive points, and keep a repeated one apart", () => {
  expect(ranges([5, 3, 4, 9, 9])).toEqual([[3, 5], [9, 9], [9, 9]]);
  expect(ranges([])).toEqual([]);
});

test("names and literals", () => {
  expect(cname("lazy_or")).toBe("LazyOr");
  expect(cname("compound_assign")).toBe("CompoundAssign");
  expect(anttString('a"b\\c')).toBe('"a\\"b\\\\c"');
  expect(juliaString('"a\\$b"')).toBe("a$b");
  expect(juliaString('"\\"\\\\\\n\\x41\\u2208"')).toBe('"\\\nA∈');
  expect(juliaString('"\\e"')).toBe("\\e"); // Python keeps an escape it doesn't know
});

test("the dumper is fed each kind by its text, unless that is a word", () => {
  expect(feed([["Plus", ""], ["UnicodeOperator", "(u32)"], ["KwIf", ""], ["CompoundOp", ""], ["Identifier", ""]])).toBe(
    "Plus\t+\t+\nKwIf\t\tif\nCompoundOp\t\tOperator\nIdentifier\t\tIdentifier\n",
  );
});

test("generate reads the dumper's lines into classes, precedences and tables", () => {
  const found: [string, string][] = [["Plus", ""], ["KwIf", ""], ["UnicodeOperator", "(u32)"]];
  const out = ["Plus\tplus\toperator,takes_suffix_flag\tplus\t\"+\"", "KwIf\t\tkeyword\t-\t\"if\"", "U+8853\tplus\toperator\t-\t\"⊕\"", "U+8854\tplus\toperator\t-\t\"⊖\"", ""].join("\n");
  const { files, printed } = generate(found, ["Token", "Call"], out, "1.14.0");
  const spec = files.get("specs/Classes.antt") ?? "";
  expect(spec).toContain("prec Plus = Plus\n");
  expect(spec).toContain("is_keyword KwIf = true\n");
  expect(spec).toContain("is_operator (UnicodeOperator p) = in_ranges p classes-OPERATOR_POINTS\n");
  expect(spec).toContain("op_length Plus = 1\n");
  expect(spec).toContain('kind_text KwIf = bytes "if"\n');
  expect(spec).toContain("head_code Call = 1001\n");
  expect(spec).toContain("from std.Bool use Bool, cond, false, true\n");
  const rt = files.get("src/classes.rt") ?? "";
  expect(rt).toContain("pub const PREC_PLUS: [u32; 2] = [\n    8853, 8854,\n];\n");
  expect(rt).toContain("        Kind::KwIf => bytes_of(&[105, 102]),\n");
  expect(files.get("lemmas/Classes.antt")).toContain("is_keyword-code KwIf = refl\n");
  expect(printed).toContain("'plus': 2,");
  expect(printed).toContain("'operator': (1, 2),");
  expect(() => generate(found, [], "Plus\tplus,times\t\t-\t\"+\"\n", "1.14.0")).toThrow();
  expect(() => generate(found, [], "Plus\tplus\t\ttimes\t\"+\"\n", "1.14.0")).toThrow("a suffix changes the precedence");
});
