// Tests of tools/typescript/src/symbol_index.ts (#166), over small libraries made for the test.
import { afterEach, beforeEach, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { splitLines } from "../lib/toolkit.ts";
import { index, moduleOf, parse, sources, type Source } from "./symbol_index.ts";

let dir = "";
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "symbol_index-"));
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

function put(path: string, text: string): string {
  const p = join(dir, path);
  mkdirSync(join(p, ".."), { recursive: true });
  writeFileSync(p, text);
  return p;
}

const LIST = [
  "-- Copyright 2026",
  "-- The list functions.",
  "",
  "mod _ {A : Type} where",
  "  -- How many there are.",
  "  abbrev pub length : List A → ℕ",
  "  length [] = zero",
  "",
  "  -- ---- `take` and `drop`",
  "",
  "  -- one more element",
  "  pub take-suc : (l : List A) (j : ℕ) → j < length l",
  "      → take (suc j) l ≡ take j l ++ [ get_or l j d ]",
  "  take-suc l j = refl",
  "",
  "-- ── rule sets",
  "-- for `simp`: lengths",
  "pub ruleset lengths = (length-append,",
  "    length-take)",
  "pub data Tree : Type where",
  "  leaf : Tree",
  "pub record R : Type 0 where",
  "  pub f : ⊤",
  "record S : Type 0 where",
  "  pub g : ⊤",
  "pub h : ⊤",
  "",
].join("\n");

test("each declaration has its kind, signature, line, section and summary", () => {
  const d = parse(LIST);
  expect(d.map((x) => `${x.kind} ${x.name}`)).toEqual([
    "definition length",
    "lemma take-suc",
    "ruleset lengths",
    "data Tree",
    "record R",
    "lemma h",
  ]);
  const [length, take, lengths, tree, r, h] = d;
  expect(length).toMatchObject({ signature: "List A → ℕ", line: 6, section: "", summary: "How many there are." });
  expect(take).toMatchObject({
    signature: "(l : List A) (j : ℕ) → j < length l → take (suc j) l ≡ take j l ++ [ get_or l j d ]",
    line: 12,
    section: "`take` and `drop`",
    summary: "one more element",
  });
  expect(lengths).toMatchObject({ signature: "length-append, length-take", members: ["length-append", "length-take"] });
  expect(lengths).toMatchObject({ section: "rule sets", summary: "for `simp`: lengths" });
  expect(tree).toMatchObject({ signature: ": Type" });
  expect(r).toMatchObject({ signature: ": Type 0" });
  // A record's fields (public or not) aren't listed, and a blank line ends a summary.
  expect(h).toMatchObject({ summary: "", line: 26 });
});

test("a license header is no summary, and a statement stops at its definition's first clause", () => {
  const d = parse("-- Copyright 2026\npub x : ℕ\n  → ℕ\n  x n = n\n");
  expect(d[0]).toMatchObject({ signature: "ℕ → ℕ", summary: "" });
});

test("lines split as Python's splitlines does", () => {
  expect(splitLines("a\r\nb\rc\n")).toEqual(["a", "b", "c"]);
  expect(splitLines("a\n\n")).toEqual(["a", ""]);
});

test("modules are named by their source's prefix and path, without Lib", () => {
  const s: Source = { library: "native", prefix: "native", root: "/r/src", reach: 2, note: "" };
  expect(moduleOf(s, "/r/src/Lib/Nat/Div.antt")).toBe("native.Nat.Div");
});

test("sources list AnTT's, Rattle's and the crates' libraries, each with its reach", () => {
  const rattle = join(dir, "rattle");
  mkdirSync(join(rattle, "rattle/library/core/specs"), { recursive: true });
  put("rattle/rattle/logic/sep/antt-project.json", '{"name": "RattleSep"}');
  mkdirSync(join(rattle, "rattle/logic/sep/src"), { recursive: true });
  put("rattle/rattle/logic/sep/tests/antt-project.json", '{"name": "Nope"}');
  mkdirSync(join(rattle, "rattle/logic/sep/tests/src"), { recursive: true });
  mkdirSync(join(dir, "nat/specs"), { recursive: true });
  mkdirSync(join(dir, "nat/proofs"), { recursive: true });
  const s = sources(rattle, new Map([["nat", join(dir, "nat")]]));
  expect(s.map((x) => `${x.library} ${x.prefix} ${x.reach} ${x.note}`.trim())).toEqual([
    "native native 2",
    "std std 2",
    "Rattle.core Rattle.core.specs 2",
    "RattleSep RattleSep 2",
    "nat Rattle.nat.specs 1",
    "nat Rattle.nat.crate.proofs 0 only within nat",
  ]);
});

test("the cache is used while a file is unchanged, and a file is parsed again only when its text changes", () => {
  const file = put("lib/src/A.antt", "pub a : ⊤\n");
  const src: Source[] = [{ library: "L", prefix: "L", root: join(dir, "lib/src"), reach: 2, note: "" }];
  const cache = join(dir, "build/cache.json");
  const first = index(src, cache);
  expect(first.stats).toMatchObject({ files: 1, parsed: 1, records: 1 });
  expect(first.symbols[0]).toMatchObject({ library: "L", module: "L.A", file, line: 1, name: "a" });
  expect(index(src, cache).stats).toMatchObject({ unread: 1, parsed: 0 });
  // Touched, the same text: hashed, not parsed.
  utimesSync(file, new Date(), new Date(Date.now() + 5000));
  expect(index(src, cache).stats).toMatchObject({ rehashed: 1, parsed: 0 });
  writeFileSync(file, "pub a : ⊤\npub b : ⊤\n");
  utimesSync(file, new Date(), new Date(Date.now() + 10000));
  const changed = index(src, cache);
  expect(changed.stats).toMatchObject({ parsed: 1, records: 2 });
  expect(index(src, cache, true).stats).toMatchObject({ parsed: 1 });
});
