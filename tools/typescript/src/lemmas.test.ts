// Tests of tools/typescript/src/lemmas.ts (carried over from tools/python/lemmas_test.py, #829), over a
// small library made for the test.
import { afterEach, beforeEach, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { score, search } from "./lemmas.ts";
import { index, sources, type Sym } from "./symbol_index.ts";

let dir = "";
let symbols: Sym[] = [];

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "lemmas-"));
  const rattle = join(dir, "rattle");
  mkdirSync(join(rattle, "antt/lib/native/src"), { recursive: true });
  writeFileSync(
    join(rattle, "antt/lib/native/src/List.antt"),
    "pub take-suc : (l : List A) (j : ℕ) → j < length l\n" +
      "    → take (suc j) l ≡ take j l ++ [ get_or l j d ]\n" +
      "take-suc l j = refl\n" +
      "pub ruleset lengths = (length-append, length-take)\n",
  );
  const nat = join(dir, "verne/crates/nat");
  mkdirSync(join(nat, "proofs"), { recursive: true });
  writeFileSync(
    join(nat, "proofs/Limbs.antt"),
    "pub take-snoc : (xs : List ℕ) (i : ℕ) → take (i + 1) xs ≡ take i xs ++ [ get_or xs i 0 ]\n",
  );
  symbols = index(sources(rattle, new Map([["nat", nat]])), join(dir, "cache.json")).symbols;
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const found = (name: string, module: string) => symbols.find((s) => s.name === name && s.module === module);

test("statements run over lines, and modules are named", () => {
  const statement = found("take-suc", "native.List")?.signature ?? "";
  expect(statement).toContain("take (suc j) l ≡ take j l ++ [ get_or l j d ]");
  expect(statement).not.toContain("refl");
  expect(found("take-snoc", "Rattle.nat.crate.proofs.Limbs")).toBeDefined();
});

test("rule sets are listed", () => {
  expect(found("lengths", "native.List")?.kind).toBe("ruleset");
  expect(search(symbols, [], false, true).map((h) => h.sym.name)).toEqual(["lengths"]);
});

test("the shared lemma ranks above a crate copy", () => {
  const hits = search(symbols, ["take", "++", "get_or"], false, false);
  expect(hits.map((h) => h.sym.name)).toEqual(["take-suc", "take-snoc"]);
  expect(hits[1]?.sym.note).toBe("only within nat");
});

test("a name's pieces match words", () => {
  expect(score(["div", "mul", "le"], "div-mul-le_self", "(n m : ℕ) → n / m * m ≤ n", false)).not.toBeNull();
});

test("a record's fields are not lemmas", () => {
  const lib = join(dir, "x");
  mkdirSync(lib);
  writeFileSync(join(lib, "M.antt"), "pub record R : Type 0 where\n  pub f : ⊤\n  pub g : ⊤\n\npub h : ⊤\n");
  const syms = index([{ library: "X", prefix: "X", root: lib, reach: 2, note: "" }], join(dir, "x.json")).symbols;
  expect(search(syms, ["⊤"], false, false).map((h) => h.sym.name)).toEqual(["h"]);
});

test("a repeated word asks for repeats", () => {
  // #515: `drop drop` found `drop`'s 208 statements, not `drop-drop` among the first.
  const twice = "(m n : ℕ) (l : List A) → drop m (drop n l) ≡ drop (n + m) l";
  const once = "(i : ℕ) (l : List A) → length (drop i l) ≡ length l - i";
  expect(score(["drop", "drop"], "drop-drop", twice, false)).not.toBeNull();
  expect(score(["drop", "drop"], "length-drop", once, false)).toBeNull();
  expect(score(["drop"], "length-drop", once, false)).not.toBeNull();
});

test("a word must be mentioned", () => {
  expect(score(["reverse"], "take-suc", "take (suc j) l ≡ take j l", false)).toBeNull();
});

test("a word matches a whole symbol, as Python's Unicode \\w splits them", () => {
  // `get_elem?` is one symbol, `ℕ₁` too; `(` is never part of one.
  expect(score(["get_elem?"], "x", "get_elem? l i ≡ none", false)).not.toBeNull();
  expect(score(["ℕ₁"], "x", "(n : ℕ₁) → n ≡ n", false)).not.toBeNull();
  expect(score(["drop"], "x", "drop_next l ≡ l", false)).not.toBeNull(); // by substring, as Python's `count`
  expect(score(["drop", "drop"], "x", "drop_next l ≡ l", false)).toBeNull();
});
