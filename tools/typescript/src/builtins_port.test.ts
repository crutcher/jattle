// Tests of tools/typescript/src/builtins_port.ts (#1766): reading the old copies, the rows a layer adds,
// renumbering, and resolving the old copies' conflict blocks.
import { expect, test } from "bun:test";
import { decodeRattle, flagOf, newRows, readOld, renumber, resolveOld } from "./builtins_port.ts";

const spec = (extra: string, ops: number, names: string[]) =>
  [
    "abbrev pub table : List Builtin",
    "table =",
    '  entry (bytes "+") 1 false false 1 none ∷',
    '  entry (bytes "÷") 2 false false 2 (some 2) ∷',
    '  entry (bytes "div") 2 false false 2 (some 2) ∷',
    extra,
    '  entry (bytes "add_float") 100 false false 2 (some 2) ∷',
    '  entry (bytes "Core.Intrinsics.add_float") 100 false false 2 (some 2) ∷',
    "  []",
    "",
    "abbrev pub OPS : ℕ",
    `OPS = ${ops}`,
    "",
    "abbrev pub fn_names : List (List ℕ)",
    "fn_names =",
    ...names.map((n) => `  bytes "${n}" ∷`),
    "  []",
    "",
    "abbrev pub proc_op : ℕ → Bool",
    "proc_op k = leb 42 k && leb k 48",
    "",
    "abbrev pub core_op : ℕ → Bool",
    "core_op k = eqb k 3",
    "",
    "abbrev pub fn_op : ℕ → Bool",
    "fn_op k = leb 1 k && leb k OPS && not (eqb k 4)",
    "",
  ].join("\n");
const driver = (names: string[]) =>
  ["fn name(k: u64) -> &'static [u8] {", "    match k {", ...names.map((n, i) => `        ${i} => b"${n}",`), "    }", "}", "fn intrinsic_name(k: u64) {}"].join("\n");

test("the old flags read as predicates", () => {
  const f = flagOf("leb 1 k && leb k OPS && not (leb 28 k && leb k 30) && not (eqb k 35)", 57);
  expect([1, 27, 28, 30, 31, 35, 57, 58].map(f)).toEqual([true, true, false, false, true, false, true, false]);
  expect(() => flagOf("process.exit(1)", 1)).toThrow();
});

test("a layer's new names become rows: an op, an alias of it, an intrinsic; derived paths left out", () => {
  const base = readOld(spec("", 2, ["+", "div"]), driver(["+", "÷"]));
  const head = readOld(
    spec(
      [
        '  entry (bytes "isa") 3 false false 2 (some 2) ∷',
        '  entry (bytes "≈") 3 false false 2 (some 2) ∷',
        '  entry (bytes "Char") 4 false false 1 (some 1) ∷',
        '  entry (bytes "sub_float") 101 false false 2 (some 2) ∷',
        '  entry (bytes "Core.Intrinsics.sub_float") 101 false false 2 (some 2) ∷',
      ].join("\n"),
      4,
      ["+", "div", "isa", "Char"],
    ),
    driver(["+", "÷", "isa", "Char"]),
  );
  const { lines, headOps } = newRows(base, head, new Map([["≈", "approx"]]));
  expect(lines).toEqual([
    "isa\tisa\top\tfalse\tfalse\t2\t2\tcore,fuzz",
    "approx\t≈\t=isa\tfalse\tfalse\t2\t2\t-",
    "char\tChar\top\tfalse\tfalse\t1\t1\tnofn,fuzz",
    "sub_float\tsub_float\tintrinsic\tfalse\tfalse\t2\t2\t-",
  ]);
  expect([...headOps]).toEqual([
    ["isa", 3],
    ["char", 4],
    ["sub_float", 101],
  ]);
  expect(() => newRows(base, head, new Map())).toThrow(/--key '≈=KEY'/);
});

test("numbers move in the layer's lines", () => {
  const moved = new Map([[58, 69]]);
  expect(renumber("    if o == 58 {", moved)).toBe("    if o == 69 {");
  expect(renumber("  cond (eqb o 58) x (eqb k 580)", moved)).toBe("  cond (eqb o 69) x (eqb k 580)");
  expect(renumber("w.if-o-eq58.is, w.if-o-eq5.is", moved)).toBe("w.if-o-eq69.is, w.if-o-eq5.is");
  expect(renumber("let x = 58;", moved)).toBe("let x = 58;");
});

test("conflicts of the old copies resolve to main's side; others are left", () => {
  const text = [
    "a",
    "<<<<<<< HEAD",
    "pub use crate::ops::{canon};",
    "||||||| base",
    "=======",
    "    if k == 58 {",
    '        return b"codeunit";',
    "    }",
    ">>>>>>> layer",
    "b",
    "<<<<<<< HEAD",
    "x",
    "=======",
    "    if o == 58 { handle() }",
    ">>>>>>> layer",
  ].join("\n");
  const r = resolveOld(text);
  expect(r.kept).toBe(1);
  expect(r.left).toBe(1);
  expect(r.text.split("\n").slice(0, 3)).toEqual(["a", "pub use crate::ops::{canon};", "b"]);
});

test("Rattle byte strings decode", () => {
  expect(decodeRattle("\\xc3\\xb7")).toBe("÷");
});
