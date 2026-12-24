#!/usr/bin/env bun
/**
 * The symbol index (#166): every public declaration of AnTT's libraries, Rattle's libraries and Verne's
 * crates, read once and cached by file hash, so that a search (`lemmas.ts`) reads the index rather than
 * every source.
 *
 *     bun tools/typescript/src/symbol_index.ts                 build or refresh the index; print its size
 *     bun tools/typescript/src/symbol_index.ts --rebuild       reread every source, ignoring the cache
 *     bun tools/typescript/src/symbol_index.ts --json          every record, one JSON object per line
 *
 * Each record carries:
 * - its **hierarchy**: the library (`native`, `std`, `Rattle.core`, `RattleIntegers`, or a Verne crate's
 *   name), the module to import from, and the section header it sits under (`-- ---- title`,
 *   `-- ── title` or `-- ## title`), if any;
 * - its **kind**: `lemma` (a `pub NAME : T`, a lemma or an opaque definition), `definition` (marked
 *   `abbrev` or `unfoldable`, so it computes), `ruleset` (with its members), `data` or `record`;
 * - its **signature**, as written, on one line;
 * - its **location** (`file:line`) and **reach**: 2 for AnTT's and Rattle's libraries, 1 for a Verne
 *   crate's `specs/` and `lemmas/` (importable from other crates), 0 for a crate's `proofs/` (only
 *   within the crate);
 * - its **summary**: the comment lines just above it, if any.
 *
 * Beside the records, it lists every **name** each file declares, with how (`lemmas.ts --symbols`, #794):
 * private AnTT declarations, data constructors and `mutual` blocks' names as well as public ones, and a
 * Verne crate's Rattle items (`fn`, `struct`, `enum`, `const`, `mod`, ..., and an `impl`'s or a trait's
 * functions as `OWNER::NAME`).
 *
 * Where it looks is `sources()`: AnTT's `native` and `std`, Rattle's libraries' specs, Rattle's logic
 * libraries (each named by its `antt-project.json`), and each Verne crate's `src/`, `specs/`, `lemmas/`
 * and `proofs/` (`.antt` and `.rt` files; `src/` gives names only). The cache is `build/symbol_index/cache.json` (git-ignored). A file whose size and mtime are
 * unchanged is taken from it unread; one that changed is read and hashed, and parsed again only if its
 * hash differs. `RATTLE` names the Rattle checkout (by default the repository's sibling `rattle`).
 */
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, readdirSync, renameSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";

export const ROOT = join(import.meta.dir, "../../..");
export const RATTLE = process.env.RATTLE ?? join(ROOT, "..", "rattle");
export const CACHE = join(ROOT, "build", "symbol_index", "cache.json");
/** Bumped whenever `parse` changes what it gives, so an old cache is reread. */
const VERSION = 2;

export type Kind = "lemma" | "definition" | "ruleset" | "data" | "record";

/** What one file declares: the part of a record that depends only on the file's text. */
export type Decl = {
  kind: Kind;
  name: string;
  signature: string;
  line: number;
  section: string;
  summary: string;
  members?: string[];
};

/**
 * One name a file declares, public or not, and how (`pub`, `abbrev pub`, `private`, `constructor of T`,
 * `pub fn`, ...): every name, where a `Decl` is a public declaration's whole record.
 */
export type Name = { name: string; how: string; line: number };

/**
 * One library root: its name, the module prefix its files are named under, its reach, and the file
 * suffixes read. A Verne crate's roots also give its part (`src`, `specs`, `lemmas` or `proofs`).
 */
export type Source = {
  library: string;
  prefix: string;
  root: string;
  reach: 0 | 1 | 2;
  note: string;
  suffixes?: string[];
  part?: string;
};

type Place = { library: string; module: string; file: string; reach: 0 | 1 | 2; note: string; part: string };
export type Sym = Decl & Place;
export type Named = Name & Place;

// Python's `\w` knows Unicode letters and digits; JavaScript's knows only ASCII.
const W = String.raw`[\p{L}\p{N}_]`;
const DECL = /^\s*(abbrev |unfoldable )?pub ([^\s:]+) :(.*)$/u;
const RULESET = /^\s*pub ruleset ([^\s=]+)\s*=\s*\((.*)$/u;
const RECORD = new RegExp(String.raw`^\s*(pub )?record (\S+) (.*)(?<!${W})where\s*$`, "u");
const DATA = /^\s*pub data (\S+)(.*)$/u;
const SECTION = /^\s*-- (?:-{3,}|─{2,}|#{1,4}) (.*?)[\s─-]*$/u;
const COMMENT = /^\s*--(?: ?)(.*)$/u;
const isWord = (c: string | undefined) => c !== undefined && new RegExp(W, "u").test(c);

/** Python's `str.splitlines()`. */
export function splitLines(text: string): string[] {
  const lines = text.split(/\r\n|[\n\r\v\f\x1c-\x1e\x85\u2028\u2029]/u);
  if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
  return lines;
}

/** Python's `" ".join(s.split())`. */
export const squash = (s: string) => s.split(/\s+/u).filter(Boolean).join(" ");

const indentOf = (line: string) => line.length - line.trimStart().length;

/** Whether `line` starts (after spaces) with `name` as a whole word, as Python's `\s*NAME\b` matches. */
function startsWithName(line: string, name: string): boolean {
  const body = line.trimStart();
  if (!body.startsWith(name)) return false;
  return isWord(name[name.length - 1]) !== isWord(body[name.length]);
}

/** The comment block just above line `i`: its text, joined, without section headers or license lines. */
function summaryAbove(lines: string[], i: number): string {
  const out: string[] = [];
  for (let j = i - 1; j >= 0; j--) {
    const line = lines[j] ?? "";
    const m = COMMENT.exec(line);
    if (!m || SECTION.test(line)) break;
    const text = (m[1] ?? "").trim();
    if (/^(Copyright|SPDX-License-Identifier)/.test(text)) break;
    out.unshift(text);
  }
  return squash(out.join(" "));
}

/** Every public declaration of one `.antt` file, in order. */
export function parse(text: string): Decl[] {
  const lines = splitLines(text);
  const out: Decl[] = [];
  let section = "";
  let recordIndent: number | null = null;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i] ?? "";
    const indent = indentOf(line);
    // A record's `pub` fields aren't declarations to import: skip the record's indented body.
    if (recordIndent !== null) {
      if (line.trim() && indent <= recordIndent) recordIndent = null;
      else continue;
    }
    const header = SECTION.exec(line);
    if (header) {
      section = header[1] ?? "";
      continue;
    }
    const rec = RECORD.exec(line);
    if (rec) {
      recordIndent = indent;
      if (rec[1]) {
        out.push({ kind: "record", name: rec[2] ?? "", signature: squash(rec[3] ?? ""), line: i + 1, section, summary: summaryAbove(lines, i) });
      }
      continue;
    }
    const data = DATA.exec(line);
    if (data) {
      const signature = squash((data[2] ?? "").replace(/(?<![\p{L}\p{N}_])where\s*$/u, ""));
      out.push({ kind: "data", name: data[1] ?? "", signature, line: i + 1, section, summary: summaryAbove(lines, i) });
      continue;
    }
    const m = DECL.exec(line);
    const r = m ? null : RULESET.exec(line);
    if (!m && !r) continue;
    const name = (m ? m[2] : r?.[1]) ?? "";
    let statement = ((m ? m[3] : r?.[2]) ?? "").trim();
    const start = i;
    // The statement goes on over indented lines, until the definition or a blank line.
    for (;;) {
      const next = lines[i + 1];
      if (next === undefined || !/^[ \t]/.test(next) || !next.trim()) break;
      const body = next.trimStart();
      if (body.startsWith("--") || body.startsWith("unfolding") || DECL.test(next) || RULESET.test(next)) break;
      if (m && startsWithName(next, name)) break;
      i += 1;
      statement += " " + next.trim();
    }
    const summary = summaryAbove(lines, start);
    if (r) {
      const signature = squash(statement.replace(/\)+$/u, "").trim());
      const members = signature.split(",").map((s) => s.trim()).filter(Boolean);
      out.push({ kind: "ruleset", name, signature, line: start + 1, section, summary, members });
    } else {
      const kind = m?.[1] ? "definition" : "lemma";
      out.push({ kind, name, signature: squash(statement), line: start + 1, section, summary });
    }
  }
  return out;
}

// Every name a file declares (#794, ported from napes's `lemmas.py --symbols`, #995): an AnTT
// declaration, private or not, and a block whose lines may declare names too; a Rattle item, and an
// `impl`, `trait` or `mod` whose functions go by its name.
const NAMED = /^\s*((?:(?:pattern|abbrev|unfoldable|instance|pub) )*)([^\s:(){}]+)(?: \{[^{}]*\})* :(?: |$)/u;
const BLOCK = new RegExp(String.raw`^\s*(?:abbrev |unfoldable )?((?:pub )?(?:data|record)|mutual)(?!${W})(?: ([^\s:]+))?`, "u");
const ITEM = new RegExp(
  String.raw`^(\s*)((?:pub(?:\(${W}+\))? )?(?:const )?(?:fn|struct|enum|const|static|type|trait|mod|macro_rules!)) (${W}+)`,
  "u",
);
const OWNER = new RegExp(String.raw`^(?:pub(?:\(${W}+\))? )?(?:impl(?:<[^{]*?>)?|trait|mod) (${W}+)[^{]*\{`, "u");

/**
 * The names an AnTT file declares: at the top, in a `mutual` block, or as a data type's constructor.
 * A record's fields go by the record's name.
 */
export function anttNames(lines: string[]): Name[] {
  const out: Name[] = [];
  // Around the line: its kind, its name, its indent, and its own lines' indent.
  const blocks: { kind: string; name: string | undefined; indent: number; inner: number | null }[] = [];
  lines.forEach((line, k) => {
    if (!line.trim() || line.trimStart().startsWith("--")) return;
    const indent = indentOf(line);
    while (blocks.length && indent <= (blocks[blocks.length - 1]?.indent ?? 0)) blocks.pop();
    const inside = blocks[blocks.length - 1];
    if (inside && inside.inner === null) inside.inner = indent;
    if (indent !== (inside ? inside.inner : 0) || (inside && inside.kind.endsWith("record"))) return;
    const block = BLOCK.exec(line);
    const rules = block ? null : RULESET.exec(line);
    const named = block || rules ? null : NAMED.exec(line);
    if (block) {
      if (block[2]) out.push({ name: block[2], how: block[1] ?? "", line: k + 1 });
      blocks.push({ kind: block[1] ?? "", name: block[2], indent, inner: null });
    } else if (rules) {
      out.push({ name: rules[1] ?? "", how: "pub ruleset", line: k + 1 });
    } else if (named) {
      const how = inside?.name ? `constructor of ${inside.name}` : (named[1] ?? "").trim() || "private";
      out.push({ name: named[2] ?? "", how, line: k + 1 });
    }
  });
  return out;
}

/**
 * The items a Rattle file declares. A function in an `impl` of a type, a `trait` or a `mod` is
 * `OWNER::NAME`; one in an `impl` of a trait isn't listed, since the trait names it.
 */
export function rattleNames(lines: string[]): Name[] {
  const out: Name[] = [];
  let owner: string | undefined;
  lines.forEach((line, k) => {
    if (line[0] !== undefined && line[0].trim()) {
      const m = OWNER.exec(line);
      owner = m && !line.includes(" for ") ? m[1] : undefined;
    }
    const m = ITEM.exec(line);
    if (m && !m[1]) out.push({ name: m[3] ?? "", how: m[2] ?? "", line: k + 1 });
    else if (m && owner && (m[1] ?? "").length === 4) out.push({ name: `${owner}::${m[3]}`, how: m[2] ?? "", line: k + 1 });
  });
  return out;
}

/** Every file under `dir` whose name ends in `suffix`, sorted as Python sorts paths (part by part). */
export function walk(dir: string, suffix: string | string[]): string[] {
  const suffixes = typeof suffix === "string" ? [suffix] : suffix;
  const out: string[] = [];
  const visit = (d: string) => {
    let entries;
    try {
      entries = readdirSync(d, { withFileTypes: true });
    } catch {
      return;
    }
    for (const e of entries) {
      const p = join(d, e.name);
      if (e.isDirectory()) visit(p);
      else if (suffixes.some((x) => e.name.endsWith(x)) && (e.isFile() || (e.isSymbolicLink() && statSync(p, { throwIfNoEntry: false })?.isFile()))) out.push(p);
    }
  };
  visit(dir);
  return out.sort(comparePaths);
}

export function comparePaths(a: string, b: string): number {
  const pa = a.split("/");
  const pb = b.split("/");
  for (let i = 0; i < Math.min(pa.length, pb.length); i++) {
    const x = pa[i] ?? "";
    const y = pb[i] ?? "";
    if (x !== y) return x < y ? -1 : 1;
  }
  return pa.length - pb.length;
}

const isDir = (p: string) => statSync(p, { throwIfNoEntry: false })?.isDirectory() ?? false;

/**
 * Verne's top-level crates, name → absolute directory: each package under `crates/` with a
 * `rattle_library` or `rattle_binary` and a `src/`, not inside another such package (as
 * `tools/python/crate_dirs.py` finds them, #778).
 */
export function verneCrates(root: string = ROOT): Map<string, string> {
  const listed = spawnSync("git", ["ls-files", "*BUILD.bazel"], { cwd: root, encoding: "utf8" }).stdout ?? "";
  const pkgs = new Set<string>();
  for (const build of listed.split("\n").filter(Boolean)) {
    const pkg = dirname(build);
    if (!pkg.startsWith("crates/") || !isDir(join(root, pkg, "src"))) continue;
    const text = readFileSync(join(root, build), "utf8");
    if (/rattle_(library|binary)\(\s*name\s*=\s*"[^"]+"/.test(text)) pkgs.add(pkg);
  }
  const out = new Map<string, string>();
  for (const pkg of [...pkgs].sort(comparePaths)) {
    const parts = pkg.split("/");
    if (parts.slice(1, -1).some((_, k) => pkgs.has(parts.slice(0, k + 2).join("/")))) continue;
    const name = parts[parts.length - 1] ?? pkg;
    if (out.has(name)) throw new Error(`two crates named ${name}: ${out.get(name)} and ${pkg}`);
    out.set(name, join(root, pkg));
  }
  return out;
}

/** The library roots searched, in order: AnTT's, Rattle's, then Verne's crates by name. */
export function sources(rattle: string = RATTLE, crates: Map<string, string> = verneCrates()): Source[] {
  const out: Source[] = [
    { library: "native", prefix: "native", root: join(rattle, "antt/lib/native/src"), reach: 2, note: "" },
    { library: "std", prefix: "std", root: join(rattle, "antt/lib/src"), reach: 2, note: "" },
  ];
  const library = join(rattle, "rattle/library");
  const names = isDir(library) ? readdirSync(library).filter((n) => isDir(join(library, n, "specs"))) : [];
  for (const n of names.sort()) {
    out.push({ library: `Rattle.${n}`, prefix: `Rattle.${n}.specs`, root: join(library, n, "specs"), reach: 2, note: "" });
  }
  // Rattle's logic libraries (RattleIntegers, RattleIeee, RattleSep, ...), each named by its antt-project.json.
  for (const project of walk(join(rattle, "rattle/logic"), "antt-project.json")) {
    if (project.includes("/tests/") || !project.endsWith("/antt-project.json")) continue;
    let name: unknown;
    try {
      name = JSON.parse(readFileSync(project, "utf8")).name;
    } catch {
      continue;
    }
    const src = join(dirname(project), "src");
    if (typeof name === "string" && name && isDir(src)) out.push({ library: name, prefix: name, root: src, reach: 2, note: "" });
  }
  for (const [n, dir] of [...crates].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))) {
    const add = (sub: string, prefix: string, reach: 0 | 1, note = "") => {
      if (isDir(join(dir, sub))) {
        out.push({ library: n, prefix, root: join(dir, sub), reach, note, suffixes: [".antt", ".rt"], part: sub });
      }
    };
    // `src/` gives names (its Rattle items) to `--symbols`, not lemmas to a search.
    add("src", `Rattle.${n}`, 1);
    add("specs", `Rattle.${n}.specs`, 1);
    add("lemmas", `Rattle.${n}.specs.Lemmas`, 1);
    add("proofs", `Rattle.${n}.crate.proofs`, 0, `only within ${n}`);
  }
  return out;
}

/** The module a file declares: its source's prefix, then its path, leaving out `Lib` directories. */
export function moduleOf(source: Source, file: string): string {
  const parts = relative(source.root, file).replace(/\.(antt|rt)$/, "").split("/").filter((p) => p !== "Lib");
  return [source.prefix, ...parts].join(".");
}

type Entry = { size: number; mtimeMs: number; hash: string; decls: Decl[]; names: [string, string, number][] };
type Cache = { version: number; files: Record<string, Entry> };

export type Stats = { files: number; unread: number; rehashed: number; parsed: number; records: number; names: number };

function loadCache(path: string): Cache {
  try {
    const c = JSON.parse(readFileSync(path, "utf8")) as Cache;
    if (c.version === VERSION && c.files) return c;
  } catch {}
  return { version: VERSION, files: {} };
}

/**
 * Every record of `srcs`, from the cache at `cachePath` where a file is unchanged, and the cache brought
 * up to date. `rebuild` rereads everything.
 */
export function index(
  srcs: Source[] = sources(),
  cachePath: string = CACHE,
  rebuild = false,
): { symbols: Sym[]; names: Named[]; stats: Stats } {
  const old = rebuild ? { version: VERSION, files: {} } : loadCache(cachePath);
  const files: Record<string, Entry> = {};
  const stats: Stats = { files: 0, unread: 0, rehashed: 0, parsed: 0, records: 0, names: 0 };
  const symbols: Sym[] = [];
  const names: Named[] = [];
  let changed = rebuild;
  for (const source of srcs) {
    if (!isDir(source.root)) continue;
    for (const file of walk(source.root, source.suffixes ?? ".antt")) {
      stats.files += 1;
      const st = statSync(file);
      let entry = old.files[file];
      if (entry && entry.size === st.size && entry.mtimeMs === st.mtimeMs) {
        stats.unread += 1;
      } else {
        const bytes = readFileSync(file);
        const hash = Bun.hash(bytes).toString(16);
        changed = true;
        if (entry && entry.hash === hash) {
          stats.rehashed += 1;
          entry = { ...entry, size: st.size, mtimeMs: st.mtimeMs };
        } else {
          stats.parsed += 1;
          const text = new TextDecoder().decode(bytes);
          const rt = file.endsWith(".rt");
          const named = (rt ? rattleNames : anttNames)(splitLines(text)).map(
            (x): [string, string, number] => [x.name, x.how, x.line],
          );
          entry = { size: st.size, mtimeMs: st.mtimeMs, hash, decls: rt ? [] : parse(text), names: named };
        }
      }
      files[file] = entry;
      const module = moduleOf(source, file);
      const place = { library: source.library, module, file, reach: source.reach, note: source.note, part: source.part ?? "" };
      for (const d of entry.decls) symbols.push({ ...d, ...place });
      for (const [name, how, line] of entry.names) names.push({ name, how, line, ...place });
    }
  }
  if (Object.keys(old.files).some((f) => !(f in files))) changed = true;
  if (changed) {
    mkdirSync(dirname(cachePath), { recursive: true });
    const tmp = `${cachePath}.${process.pid}.tmp`;
    writeFileSync(tmp, JSON.stringify({ version: VERSION, files }));
    renameSync(tmp, cachePath);
  }
  stats.records = symbols.length;
  stats.names = names.length;
  return { symbols, names, stats };
}

export function main(argv: string[]): number {
  const unknown = argv.filter((a) => a !== "--rebuild" && a !== "--json");
  if (unknown.length) {
    console.error("usage: bun tools/typescript/src/symbol_index.ts [--rebuild] [--json]");
    return 2;
  }
  const t0 = performance.now();
  const { symbols, names, stats } = index(sources(), CACHE, argv.includes("--rebuild"));
  if (argv.includes("--json")) {
    for (const s of symbols) console.log(JSON.stringify(s));
    for (const n of names) console.log(JSON.stringify({ kind: "name", ...n }));
    return 0;
  }
  const kinds = new Map<string, number>();
  for (const s of symbols) kinds.set(s.kind, (kinds.get(s.kind) ?? 0) + 1);
  const byKind = [...kinds].map(([k, n]) => `${n} ${k}`).join(", ");
  console.log(`${stats.records} records (${byKind}) and ${stats.names} names from ${stats.files} files`);
  console.log(
    `${stats.unread} files unchanged, ${stats.rehashed} touched but the same, ${stats.parsed} parsed; ` +
      `${Math.round(performance.now() - t0)} ms; cache ${relative(ROOT, CACHE)}`,
  );
  return existsSync(CACHE) ? 0 : 1;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
