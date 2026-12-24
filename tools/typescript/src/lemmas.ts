#!/usr/bin/env bun
/**
 * Finds lemmas by name or by the shape of what they state, across AnTT's libraries, Rattle's libraries
 * and Verne's crates (ported from `tools/python/lemmas.py`, #829; it searches the symbol index, #166).
 * Run it before proving a general lemma: the one you need may exist already.
 *
 *     bun tools/typescript/src/lemmas.ts drop ∷              statements that mention both `drop` and `∷`
 *     bun tools/typescript/src/lemmas.ts drop drop           `drop` at least twice, as `drop m (drop n l)` has it
 *     bun tools/typescript/src/lemmas.ts 'reverse (' ++      reverse of an append
 *     bun tools/typescript/src/lemmas.ts --name take         lemmas whose name has `take`
 *     bun tools/typescript/src/lemmas.ts --rulesets          the named rule sets, with what each holds
 *     bun tools/typescript/src/lemmas.ts drop --limit 5
 *
 * Each hit prints the module to import from (`from MODULE use NAME`) and the full statement. A word in
 * the query matches a whole symbol of the statement (`drop` doesn't match `drop_next`'s name unless
 * `--name`); hits that mention every word come first, ranked by how much of the statement the query
 * covers, so a short, exact statement beats a long one that happens to mention the words. Lemmas from
 * AnTT's and Rattle's libraries rank first, then a Verne crate's exported ones, then a crate's own
 * proofs: the widest is the one to import, and a narrower copy is a sign of a lemma proved twice.
 *
 * Where it looks is the symbol index's (`symbol_index.ts`): AnTT's `native` and `std`, Rattle's
 * libraries' specs (lemmas under `specs/Lemmas` included) and logic libraries (`RattleIntegers`,
 * `RattleIeee`, `RattleSep`, ...), and Verne's crates' `specs/` and `lemmas/` (importable from other
 * crates) and `proofs/` (only from the crate itself), marked as such. Rattle's own `proofs/`
 * directories aren't listed, since no other crate can import them. The index is cached, so a search
 * reads only the sources that changed since the last one.
 */
import { readFileSync } from "node:fs";
import { index, type Sym } from "./symbol_index.ts";

const TOKEN = /[\p{L}\p{N}_?'-]+|[^\s\p{L}\p{N}_()]+/gu;
/** Python's `len`, which counts code points. */
const len = (s: string) => (/[\uD800-\uDFFF]/.test(s) ? [...s].length : s.length);

function counter(items: string[]): Map<string, number> {
  const c = new Map<string, number>();
  for (const x of items) c.set(x, (c.get(x) ?? 0) + 1);
  return c;
}

/** Python's `str.count`: non-overlapping occurrences. */
function occurrences(text: string, part: string): number {
  if (part === "") return len(text) + 1;
  return text.split(part).length - 1;
}

/**
 * How well a declaration fits the query: null if it doesn't mention every word, as many times as the
 * query does (`drop drop` asks for two `drop`s, the shape of `drop m (drop n l)`, #515).
 */
export function score(query: string[], name: string, statement: string, byName: boolean): number | null {
  if (byName) return query.every((q) => name.includes(q)) ? 1.0 : null;
  // A word in neither the statement nor the name can't be among their symbols or the name's pieces.
  if (!query.every((q) => statement.includes(q) || name.includes(q))) return null;
  const counts = counter([...(statement.match(TOKEN) ?? []), name]);
  // A name's pieces count too, but not on top of the statement's: `div mul le` finds `div-mul-le_self`,
  // whose statement has `/` and `*`, while `drop drop` still asks the statement for two.
  const pieces = counter(name.split(/[-_]/).filter((w) => w && w !== name));
  const wanted = counter(query);
  let exact = 0;
  for (const [q, n] of wanted) {
    const c = counts.get(q) ?? 0;
    if (Math.max(c || occurrences(statement, q), pieces.get(q) ?? 0) < n) return null;
    exact += Math.min(c, n);
  }
  return exact + query.length / (1 + len(statement) / 40);
}

export type Hit = { score: number; sym: Sym };

/** The declarations that fit, best first (by score and reach, then the shorter statement). */
export function search(symbols: Sym[], query: string[], byName: boolean, rulesets: boolean): Hit[] {
  const hits: Hit[] = [];
  for (const sym of symbols) {
    if (sym.kind !== "lemma" && sym.kind !== "definition" && sym.kind !== "ruleset") continue;
    if (rulesets !== (sym.kind === "ruleset")) continue;
    const s = query.length ? score(query, sym.name, sym.signature, byName) : 1.0;
    if (s !== null) hits.push({ score: s + sym.reach, sym });
  }
  const size = new Map(hits.map((h) => [h, len(h.sym.signature)]));
  return hits.sort((a, b) => b.score - a.score || (size.get(a) ?? 0) - (size.get(b) ?? 0));
}

const USAGE = "usage: lemmas.ts [-h] [--name] [--rulesets] [--limit LIMIT] [query ...]";

export function main(argv: string[]): number {
  const query: string[] = [];
  let byName = false;
  let rulesets = false;
  let limit = 15;
  const fail = (msg: string) => {
    console.error(`${USAGE}\nlemmas.ts: error: ${msg}`);
    return 2;
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (a === "--") {
      query.push(...argv.slice(i + 1));
      break;
    } else if (a === "-h" || a === "--help") {
      const doc = /\/\*\*\n([\s\S]*?)\*\//.exec(readFileSync(import.meta.path, "utf8"))?.[1] ?? "";
      console.log(`${USAGE}\n\n${doc.replace(/^ \* ?/gm, "")}`);
      return 0;
    } else if (a === "--name") byName = true;
    else if (a === "--rulesets") rulesets = true;
    else if (a === "--limit" || a.startsWith("--limit=")) {
      const v = a === "--limit" ? argv[++i] : a.slice("--limit=".length);
      if (v === undefined || !/^\s*[-+]?\d+\s*$/.test(v)) return fail(`argument --limit: invalid int value: '${v ?? ""}'`);
      limit = parseInt(v, 10);
    } else if (/^--?[A-Za-z]/.test(a)) return fail(`unrecognized arguments: ${a}`);
    else query.push(a);
  }
  if (!query.length && !rulesets) return fail("give a query, or --rulesets");

  const hits = search(index().symbols, query, byName, rulesets);
  const shown = hits.slice(0, Math.max(0, limit < 0 ? hits.length + limit : limit));
  for (const { sym } of shown) {
    const tag = sym.note ? `  (${sym.note})` : "";
    console.log(`from ${sym.module} use ${sym.name}${tag}`);
    console.log(`    ${sym.name} ${sym.kind === "ruleset" ? "=" : ":"} ${sym.signature}`);
  }
  const n = Math.min(hits.length, limit);
  const more = hits.length > n ? " (more with --limit)" : "";
  console.log(`${n} of ${hits.length} match${hits.length === 1 ? "" : "es"}${more}`);
  return hits.length ? 0 : 1;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
