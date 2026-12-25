// Tests of tools/typescript/src/jtree_check.ts and lib/jtree.ts (ported from tools/python/jtree_check.py
// and jtree.py, #829, #1818). The round trip against Julia is compared with the Python tool's in the
// port's commit; these need no Julia.
import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { Leaf, Node, oneLine, PrintError, source, write } from "../lib/jtree.ts";
import { PyRandom } from "../lib/pyrandom.ts";
import { Gen, parseArgs, pyRepr } from "./jtree_check.ts";

test("seed 1 draws the programs and layouts the Python tool drew", () => {
  // jtree_check_testdata/seed1.txt: the first 20 of Python's `Gen(random.Random(1))`, each as its tree
  // on one line, then `repr(source(tree, gen.draw))`.
  const want = readFileSync(join(import.meta.dir, "jtree_check_testdata", "seed1.txt"), "utf8").split("\n");
  const gen = new Gen(new PyRandom(1));
  for (let i = 0; i < 20; i++) {
    const t = gen.program();
    expect(oneLine(t)).toBe(want[2 * i] ?? "");
    expect(pyRepr(source(t, gen.draw))).toBe(want[2 * i + 1] ?? "");
  }
});

const L = (t: string) => new Leaf(t, "Identifier");
const I = (t: string) => new Leaf(t, "Integer");
const call = (a: Leaf | Node, op: string, b: Leaf | Node) => new Node("call-i", [a, L(op), b]);

test("the tree's forms: one node on each line, and on one line", () => {
  const t = call(L("x"), "+", I("1"));
  expect(write(t)).toBe("(call-i\n  x::Identifier\n  +::Identifier\n  1::Integer)\n");
  expect(oneLine(t)).toBe("(call-i x::Identifier +::Identifier 1::Integer)");
  expect(oneLine(new Node("block", []))).toBe("(block)");
});

test("precedence and chains", () => {
  expect(source(call(L("a"), "+", call(L("b"), "*", L("c"))))).toBe("a + b * c");
  // A chain's own left operand would join it.
  expect(source(call(call(L("a"), "+", L("b")), "+", L("c")))).toBe("(a + b) + c");
  expect(source(call(L("a"), "-", call(L("b"), "-", L("c"))))).toBe("a - (b - c)");
  // Bit shifts bind tighter than `*`.
  expect(source(call(call(I("8"), "%", I("4")), ">>", L("y")))).toBe("(8 % 4) >> y");
  expect(source(call(I("8"), "%", call(I("4"), ">>", L("y"))))).toBe("8 % 4 >> y");
});

test("unary and juxtaposition against power, and ranges in a conditional", () => {
  expect(source(call(I("-1"), "^", I("2")))).toBe("(-1) ^ 2");
  expect(source(call(new Node("juxtapose", [I("4"), L("y")]), "^", I("2")))).toBe("(4y) ^ 2");
  expect(source(new Node("call-pre", [L("-"), I("1")]))).toBe("-(1)");
  expect(source(new Node("?", [L("a"), call(L("x"), ":", L("y")), L("b")]))).toBe("a ? (x : y) : b");
});

test("what has no source", () => {
  expect(() => source(new Node("call-pre", [L("-"), new Node("tuple-p", [L("a"), L("b")])]))).toThrow(PrintError);
  expect(() => source(new Node("block-p", []))).toThrow(PrintError);
  expect(() => source(new Node("ref", [L("x"), new Node("block", [L("a")])]))).toThrow(PrintError);
});

test("the layout is drawn: iterations three ways, and blocks on lines or after `;`", () => {
  const loop = new Node("for", [new Node("iteration", [new Node("in", [L("i"), L("x")])]), new Node("block", [])]);
  expect(new Set([0, 1, 2].map((k) => source(loop, (top) => (top === 2 ? k : 0)).split("\n")[0]))).toEqual(new Set(["for i in x", "for i = x", "for i ∈ x"]));
  expect(source(new Node("block", [L("a"), L("b")]), (top) => (top === 1 ? 1 : 0))).toBe("begin\n    a; b\nend");
});

test("Python's repr of a source", () => {
  expect(pyRepr("a\n")).toBe("'a\\n'");
  expect(pyRepr("it's")).toBe('"it\'s"');
  expect(pyRepr("x ∈ y")).toBe("'x ∈ y'");
  expect(pyRepr("\u2028")).toBe("'\\u2028'");
});

test("the command line reads as argparse's", () => {
  expect(parseArgs([])).toEqual({ count: 2000, seed: 1, rattle: false, emit: false });
  expect(parseArgs(["--count", "5000", "--seed=7", "--rattle"])).toEqual({ count: 5000, seed: 7, rattle: true, emit: false });
  expect(parseArgs(["--count", "x"])).toBe("argument --count: invalid int value: 'x'");
  expect(parseArgs(["--se", "3"])).toEqual({ count: 2000, seed: 3, rattle: false, emit: false });
});
