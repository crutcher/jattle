// Tests of tools/typescript/src/lemmas.ts (carried over from tools/python/lemmas_test.py, #829), over a
// small library made for the test.
import { afterEach, beforeEach, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative } from "node:path";
import { printSymbols, score, search } from "./lemmas.ts";
import { index, leftOut, sources, type Sym } from "./symbol_index.ts";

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

// `--symbols` (#794; carried over from napes's tests in #995).
function crateNames(files: Record<string, string>) {
  const nat = join(dir, "verne/crates/nat");
  for (const [path, text] of Object.entries(files)) {
    mkdirSync(join(nat, path, ".."), { recursive: true });
    writeFileSync(join(nat, path), text);
  }
  return index(sources(join(dir, "rattle"), new Map([["nat", nat]])), join(dir, "names.json")).names.filter((n) => n.library === "nat");
}

test("a crate's symbols: private names and code too", () => {
  // #794: a helper's name is checked against all that its crate declares.
  const names = crateNames({
    "specs/Lib.antt":
      "from native.Bool use eqb\n" +
      "-- old : a comment\n" +
      "pub record Pair : Type 0 where\n  pub left : ℕ\n\n" +
      "mutual\n" +
      "  pub data Tree : Type 0 where\n    -- A leaf.\n    leaf : Tree\n    node : Trees → Tree\n" +
      "  pub data Trees : Type 0 where\n    none_left : Trees\n\n" +
      "abbrev mutual\n  pub size : Tree → ℕ\n  size leaf = 1\n  pub sizes : Trees → ℕ\n\n" +
      "helper : (n : ℕ)\n    → n ≡ n\nhelper n = refl\n" +
      "abbrev pub fold {𝓁} : fold-given {𝓁, _}\npattern abbrev pub value : A → Flow A\n" +
      "pub ruleset lengths = (a, b)\n",
    "src/lib.rt":
      "use a::b;\npub mod limbs;\n\n/// fn doc\npub(crate) const fn low(x: u64) -> u64 {\n    let y = x;\n}\n\n" +
      "impl<T: Seq<U>> Nat<T> {\n    pub fn size(&self) -> usize {\n    }\n}\n\n" +
      "impl Drop for Nat {\n    fn drop(self) {\n    }\n}\n\nfn after() {}\n",
  });
  expect(Object.fromEntries(names.map((n) => [n.name, n.how]))).toEqual({
    limbs: "pub mod", low: "pub(crate) const fn", "Nat::size": "pub fn", after: "fn",
    Pair: "pub record", Tree: "pub data", leaf: "constructor of Tree", node: "constructor of Tree",
    Trees: "pub data", none_left: "constructor of Trees", size: "pub", sizes: "pub",
    helper: "private", fold: "abbrev pub", value: "pattern abbrev pub", lengths: "pub ruleset", "take-snoc": "pub",
  });
  const low = names.find((n) => n.name === "low");
  expect(`${relative(join(dir, "verne"), low?.file ?? "")}:${low?.line}`).toBe("crates/nat/src/lib.rt:5");
  // A crate's `src/` gives names, never lemmas to a search.
  expect(search(index(sources(join(dir, "rattle"), new Map([["nat", join(dir, "verne/crates/nat")]])), join(dir, "names.json")).symbols, ["Pair"], true, false)).toEqual([]);
});

test("symbols are printed exact first, and counted", () => {
  const names = crateNames({ "src/lib.rt": "fn a_take() {}\nfn take() {}\n" });
  const lines: string[] = [];
  const log = console.log;
  console.log = (s: string) => lines.push(s);
  try {
    expect(printSymbols(names, "nat", ["take"], 2, join(dir, "verne"))).toBe(0);
    expect(printSymbols(names, "nat", ["free"], undefined, join(dir, "verne"))).toBe(1);
  } finally {
    console.log = log;
  }
  expect(lines.slice(0, 2).map((l) => l.split(/\s+/)[0])).toEqual(["take", "a_take"]);
  expect(lines[0]).toBe("take    fn  crates/nat/src/lib.rt:2");
  expect(lines.slice(2)).toEqual(["2 of 3 names (more with --limit)", "0 of 0 names"]);
});

test("without a Rattle checkout, the libraries left out are named, and the crates' own are still searched (#1046)", () => {
  const none = join(dir, "no-rattle");
  const lines = leftOut(none);
  expect(lines[0]).toBe(`AnTT's native and std libraries, Rattle's libraries and its logic libraries left out: no Rattle checkout at ${none}`);
  expect(lines[1]).toStartWith("only Verne's crates are searched; set RATTLE to a full Rattle checkout");
  expect(lines.length).toBe(2);
  const nat = join(dir, "verne/crates/nat");
  const own = index(sources(none, new Map([["nat", nat]])), join(dir, "cache2.json")).symbols;
  expect(search(own, ["take", "++"], false, false).map((h) => h.sym.name)).toEqual(["take-snoc"]);
});

test("a checkout without a library names that library alone", () => {
  // The test's checkout has AnTT's native library only.
  const rattle = join(dir, "rattle");
  expect(leftOut(rattle)).toEqual([
    `AnTT's std library left out: ${join(rattle, "antt/lib/src")} isn't there`,
    `Rattle's libraries left out: ${join(rattle, "rattle/library")} isn't there`,
    `Rattle's logic libraries left out: ${join(rattle, "rattle/logic")} isn't there`,
    "the rest is searched; set RATTLE to a full Rattle checkout (the commit docs/TOOLCHAIN.md pins) to search what is left out: RATTLE=/path/to/rattle bun tools/typescript/src/lemmas.ts ...",
  ]);
  for (const p of ["antt/lib/src", "rattle/library", "rattle/logic"]) mkdirSync(join(rattle, p), { recursive: true });
  expect(leftOut(rattle)).toEqual([]);
});
