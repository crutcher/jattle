/**
 * Compares the parser's spec, evaluated by antt, with Julia's own parser (ported from
 * `tools/python/spec_parse.py`, #829, #1820).
 *
 * Run tools/shell/spec_check.sh first: this uses the project that it sets up under build/specdev
 * (`lib/antt.ts`). The tokens come from the proved lexer (`bazel build
 * //tests/conformance/lexer:lex_unproved` first).
 *
 *     bun tools/typescript/src/spec_parse.ts FILE.jl...            each file against its .green (and the
 *                                                                  diagnostics of its .tree) in the parse
 *                                                                  corpus, or against Julia elsewhere
 *     bun tools/typescript/src/spec_parse.ts --corpus [SUBSTRING]  the parse corpus, or the files whose
 *                                                                  path has SUBSTRING
 *     bun tools/typescript/src/spec_parse.ts --text 'SOURCE'...    texts against Julia
 *     bun tools/typescript/src/spec_parse.ts --fuzz N SEED         N random texts against Julia
 *     -v                                                           show the first difference of each file
 *                                                                  that differs
 *
 * The trees are compared as tools/green.jl writes them, and the diagnostics by kind, bytes and message.
 * The random texts are drawn from Python's `random.Random(SEED)` (`lib/pyrandom.ts`) in the Python
 * tool's order, so a seed gives the texts it gave.
 */
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative, resolve } from "node:path";
import { AnttError, anttNf } from "../lib/antt.ts";
import { cratePath } from "../lib/crate_dirs.ts";
import { juliaHeadName, juliaName, juliaTokenName } from "../lib/julia_names.ts";
import { PyRandom } from "../lib/pyrandom.ts";
import { type PyValue, pyRepr, pyValue, tuple } from "../lib/pyrepr.ts";
import { Exit, juliaCommand, rattleVariants, requireReferenceJulia, ROOT, SPACE, WORD } from "../lib/toolkit.ts";

const LEXER = join(ROOT, "bazel-bin/tests/conformance/lexer/lex_unproved");
/** The nesting limit that the spec is evaluated with. */
const DEPTH = 2000;
const D = "\\p{Nd}";

let kinds: string[] | null = null;
/** The lexer's kinds, in `Kind`'s order: the numbers the lexer prints are places in it. */
const KINDS = () => (kinds ??= rattleVariants(join(ROOT, cratePath("lexer"), "src/token.rt"), "Kind"));

/** A diagnostic: its level, first and last byte (from 1), and message. */
export type Diagnostic = [string, number, number, string];
/** A node in postorder: head, flags, span, descendants and whether it is a leaf. */
export type Node = [string, number, number, number, boolean];

export const kindName = (kind: string, point: number) => (kind === "UnicodeOperator" ? String.fromCodePoint(point) : juliaName(kind));

const QUALIFIER = new RegExp(`[\\p{L}\\p{N}_-]+\\.(?=${WORD})`, "gu");
const TOKEN = new RegExp(`^Token \\(?(${WORD}+)(?: (${D}+))?\\)?$`, "u");

/** A head as antt prints it, `Token Identifier` or `Token (UnicodeOperator 8901)` or `Call`. */
export function headName(head: string): string {
  const h = head.replace(QUALIFIER, ""); // qualified names, as `token-Kind.Colon`
  const m = TOKEN.exec(h);
  if (m) return kindName(m[1] ?? "", Number(m[2] || 0));
  return juliaHeadName(h);
}

/** JuliaSyntax's untokenize(head), from julia/julia_parse_stream.jl. */
export function untokenize(name: string, flags: number): string {
  let s = name;
  if (flags & 1) s += "-t";
  const call = flags & (3 << 3);
  s += ({ [1 << 3]: "-i", [2 << 3]: "-pre", [3 << 3]: "-post" } as Record<number, string>)[call] ?? "";
  if (["nrow", "ncat", "typed_ncat", "DotsIdentifier"].includes(name)) {
    const n = (flags >> 8) & 0xff;
    if (n) s += `-${n}`;
  } else {
    if (["string", "cmdstring", "Identifier"].includes(name)) {
      if (flags & 256) s += "-s";
      if (flags & 512) s += "-r";
    } else if (["tuple", "block", "macrocall"].includes(name)) {
      if (flags & 256) s += "-p";
    } else if (name === "quote" && flags & 256) s += "-:";
    else if (name === "toplevel" && flags & 256) s += "-;";
    else if (name === "function" && flags & 256) s += "-=";
    else if (name === "struct" && flags & 256) s += "-mut";
    else if (name === "module" && flags & 256) s += "-bare";
    if (["tuple", "call", "dotcall", "macrocall", "vect", "curly", "braces", "<:", ">:"].includes(name) && flags & 512) s += "-,";
  }
  return s;
}

/** A leaf's name in 1.14, as juliaTokenName gives it for a token the parser kept. */
export function leafName(head: string, text: Uint8Array): string {
  const h = head.replace(QUALIFIER, "");
  const m = TOKEN.exec(h);
  if (!m) return headName(h);
  return juliaTokenName(m[1] ?? "", Number(m[2] || 0), text);
}

/** The nodes in postorder, written as green.jl does; the source names the leaves. */
export function greenText(nodes: Node[], source: Uint8Array = new Uint8Array()): string {
  const out: string[] = [];
  let at = 0;
  const write = (end: number, indent: number): void => {
    const [head, flags, span, desc, leaf] = nodes[end] as Node;
    if (leaf) {
      const text = source.subarray(at, at + span);
      at += span;
      out.push("  ".repeat(indent) + `${untokenize(leafName(head, text), flags)}\t${span}`);
      return;
    }
    const name = untokenize(headName(head), flags);
    const children: number[] = [];
    let i = end - 1;
    while (i > end - 1 - desc) {
      const [h, , , d] = nodes[i] as Node;
      if (headName(h) === "TOMBSTONE") {
        i -= 1; // its children are its parent's, as JuliaSyntax reads it
        continue;
      }
      children.push(i);
      i -= d + 1;
    }
    out.push("  ".repeat(indent) + `${name}\t${span}\t${children.length}`);
    for (const c of children.reverse()) write(c, indent + 1);
  };
  if (nodes.length) write(nodes.length - 1, 0);
  return `${out.join("\n")}\n`;
}

/** The proved lexer's rows (kind, code point, length) for a source. */
function lexed(source: Uint8Array): number[][] {
  const run = spawnSync(LEXER, [], { input: source, maxBuffer: 1 << 30 });
  if (run.error !== undefined || run.status !== 0) throw new Error(`${LEXER} failed (${run.status}): ${run.error?.message ?? run.stderr}`);
  return new TextDecoder("utf-8", { fatal: true })
    .decode(run.stdout)
    .split("\n")
    .filter((l) => l)
    .map((l) => l.split("\t").map(Number));
}

/** A source's tokens, as the spec's `tok KIND LENGTH` terms. */
export function tokensOf(source: Uint8Array): string[] {
  return lexed(source).map(([k = 0, p, n]) => {
    const kind = KINDS()[k] === "UnicodeOperator" ? `(UnicodeOperator ${p})` : KINDS()[k];
    return `tok ${kind} ${n}`;
  });
}

const NODE = new RegExp(`head = ([^;]*); flags = (${D}+); span = (${D}+); descendants = (${D}+); leaf = std\\.Bool\\.(${WORD}+)`, "gu");
const DIAG = new RegExp(`first = (${D}+); stop = (${D}+); warning = std\\.Bool\\.(${WORD}+); message = ((?:${D}+ ∷ )*\\[\\])`, "gu");

/** The spec's (green text, diagnostics) for each source. */
export function specParse(sources: Uint8Array[]): [string, Diagnostic[]][] {
  const lines = [
    "from Rattle.syntax.specs.Parse use parse_all",
    "from Rattle.syntax.types use stream-Diagnostic as Diagnostic",
    "from Rattle.syntax.specs.Validate use validate",
    "from Rattle.syntax.types use tree-Node as Node",
    "from Rattle.lexer.types use",
    `    token-Token as Token, token-Kind as Kind, ${KINDS().join(", ")}`,
    "from Prim.Native.Nat use ℕ",
    "from std.List use List, [], ◌∷◌, reverse",
    "",
    "tok : Kind → ℕ → Token",
    "tok k n = record { kind = k; length = n }",
    "",
  ];
  sources.forEach((source, i) => {
    const toks = tokensOf(source);
    const src = [...source].join(", ");
    lines.push(
      `p${i} : List Node × List Diagnostic`,
      `p${i} = let s = parse_all ${DEPTH} ` + (source.length ? `[ ${src} ]` : "[]") + " " + (toks.length ? `[ ${toks.join(", ")} ]` : "[]") + " in validate s",
      "",
    );
  });
  let outs: string[];
  try {
    outs = anttNf(
      lines,
      sources.map((_, i) => `p${i}`),
    );
  } catch (e) {
    if (e instanceof AnttError) throw new Exit(e.message);
    throw e;
  }
  const spaces = new RegExp(`${SPACE}+`, "gu");
  return sources.map((source, i) => {
    const text = (outs[i] ?? "").replaceAll("\n", " ").replace(spaces, " ");
    const split = text.indexOf("first = ");
    const nodePart = split < 0 ? text : text.slice(0, split);
    const nodes = [...nodePart.matchAll(NODE)].map(
      (m): Node => [(m[1] ?? "").replace(/Rattle\.(?:lexer|syntax)\.types\./g, ""), Number(m[2]), Number(m[3]), Number(m[4]), m[5] === "true"],
    );
    const decoder = new TextDecoder("utf-8");
    const diags = [...text.matchAll(DIAG)].map((m): Diagnostic => {
      const msg = decoder.decode(Uint8Array.from([...(m[4] ?? "").matchAll(new RegExp(`${D}+`, "gu"))].map((b) => Number(b[0]))));
      return [m[3] === "true" ? "warning" : "error", Number(m[1]) + 1, Number(m[2]), msg];
    });
    return [greenText(nodes, source), diags];
  });
}

export const JULIA_DUMP = [
  "",
  "const JS = Base.JuliaSyntax",
  "function print_node(node, indent)",
  "    print(\"  \"^indent, JS.untokenize(JS.head(node); unique=false), '\\t', JS.span(node))",
  "    if JS.is_leaf(node)",
  "        println()",
  "        return",
  "    end",
  "    println('\\t', length(JS.children(node)))",
  "    for child in JS.children(node)",
  "        print_node(child, indent + 1)",
  "    end",
  "end",
  "for path in ARGS",
  "    stream = JS.ParseStream(read(path, String))",
  "    JS.parse!(stream; rule=:all)",
  "    print_node(JS.build_tree(JS.GreenNode, stream), 0)",
  "    for d in stream.diagnostics",
  "        println(\"\\x1f\", d.level, '\\t', d.first_byte, '\\t', d.last_byte, '\\t', d.message)",
  "    end",
  "    println(\"\\x1d\")",
  "end",
  "",
].join("\n");

/** Julia's (green text, diagnostics) for each source, from one Julia process. */
export function juliaParse(sources: Uint8Array[]): [string, Diagnostic[]][] {
  requireReferenceJulia();
  const dir = mkdtempSync(join(tmpdir(), "spec_parse-"));
  let out: string;
  try {
    const paths = sources.map((source, i) => {
      const path = join(dir, `${i}.jl`);
      writeFileSync(path, source);
      return path;
    });
    writeFileSync(join(dir, "dump.jl"), JULIA_DUMP);
    const [cmd = "", ...args] = juliaCommand(join(dir, "dump.jl"), ...paths);
    const run = spawnSync(cmd, args, { maxBuffer: 1 << 30 });
    if (run.error !== undefined || run.status !== 0) throw new Error(`Julia failed (${run.status}): ${run.error?.message ?? run.stderr}`);
    out = new TextDecoder("utf-8", { fatal: true }).decode(run.stdout);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  return out
    .split("\x1d\n")
    .slice(0, sources.length)
    .map((block) => {
      const lines = block.split("\n");
      const green = `${lines.filter((l) => l && !l.startsWith("\x1f")).join("\n")}\n`;
      const diags = lines
        .filter((l) => l.startsWith("\x1f"))
        .map((l): Diagnostic => {
          const f = l.slice(1).split("\t");
          return [f[0] ?? "", Number(f[1]), Number(f[2]), f[3] ?? ""];
        });
      return [green, diags];
    });
}

/** A corpus `.tree`'s diagnostics. */
export function diagnosticsOf(treeText: string): Diagnostic[] {
  const out: Diagnostic[] = [];
  for (const line of treeText.split("\n")) {
    const f = line.split("\t");
    if (f.length === 4 && (f[0] === "error" || f[0] === "warning")) out.push([f[0], Number(f[1]), Number(f[2]), f[3] ?? ""]);
  }
  return out;
}

/** A text file, as Python's text mode reads it (universal newlines). */
const readText = (path: string) => readFileSync(path, "utf8").replace(/\r\n?/g, "\n");

function expectedOf(path: string): [string, Diagnostic[]] {
  const base = path.slice(0, -".jl".length);
  if (existsSync(`${base}.green`)) return [readText(`${base}.green`), diagnosticsOf(readText(`${base}.tree`))];
  return juliaParse([readFileSync(path)])[0] as [string, Diagnostic[]];
}

// Pieces of Julia, joined at random. Most texts won't be valid Julia, which is the point: the parser has
// to agree with Julia's on its errors too.
const PIECES = [
  "a", "b", "x", "f", "A", "1", "2.0", "0x1", "1e5", "+", "-", "*", "/", "^", "=", "==", "<", "<:", ":",
  "::", "->", "=>", ".", "'", "?", "...", "&&", "||", "!", "~", "$", "@m", "@doc", "(", ")", "[", "]", "{",
  "}", ",", ";", "\n", " ", " ", " ", "if", "else", "elseif", "end", "for", "in", "while", "function",
  "begin", "let", "try", "catch", "finally", "do", "return", "struct", "where", "const", "global",
  "macro", "module", "import", "using", "export", "quote", '"s"', '"$x"', "'c'", "`c`", 'r"x"',
  "#c\n", "+=", ".+", "√", "∈", "→", "abstract type", "mutable struct", "outer", 'var"v"',
]; // prettier-ignore

/** `--fuzz`'s texts. */
export function fuzzTexts(count: number, seed: number): string[] {
  const rng = new PyRandom(seed);
  return Array.from({ length: count }, () => `${Array.from({ length: rng.randint(1, 14) }, () => rng.choice(PIECES)).join("")}\n`);
}

const CLOSERS = new Set(["Quote", "TripleQuote", "Backtick", "TripleBacktick"]);

/**
 * Whether a `'` comes right after a closing quote or backtick, where Verne reads the adjoint and Julia
 * 1.13.5's lexer a character (#47, ADR 0001 case 0002). Such texts are set aside.
 */
export function primeAfterCloser(source: Uint8Array): boolean {
  const ks = lexed(source).map(([k = 0]) => KINDS()[k]);
  return ks.some((a, i) => i + 1 < ks.length && CLOSERS.has(a ?? "") && ks[i + 1] === "Prime");
}

/** Python's `x != y` on two diagnostics lists, sorted: whether they hold different diagnostics. */
function sameDiagnostics(a: Diagnostic[], b: Diagnostic[]): boolean {
  const key = (d: Diagnostic) => JSON.stringify(d);
  const sa = a.map(key).sort();
  const sb = b.map(key).sort();
  return sa.length === sb.length && sa.every((x, i) => x === sb[i]);
}

const diagValue = (ds: Diagnostic[]): PyValue => ds.map((d) => tuple(...d));
const maybeRepr = (s: string | undefined) => (s === undefined ? "None" : pyRepr(s));

/** Compares each source's spec parse with what was expected, printing each difference; the number that differ. */
export function compare(names: string[], sources: Uint8Array[], expected: [string, Diagnostic[]][], verbose: boolean, print: (line: string) => void = console.log): number {
  let bad = 0;
  let fixed = 0;
  const mineAll = specParse(sources);
  const n = Math.min(names.length, sources.length, mineAll.length, expected.length);
  for (let k = 0; k < n; k++) {
    const name = names[k] as string;
    const source = sources[k] as Uint8Array;
    const [mine, mineD] = mineAll[k] as [string, Diagnostic[]];
    const [theirs, theirsD] = expected[k] as [string, Diagnostic[]];
    if (mine === theirs && sameDiagnostics(mineD, theirsD)) continue;
    if (primeAfterCloser(source)) {
      fixed += 1;
      continue;
    }
    bad += 1;
    if (verbose) {
      if (mine !== theirs) {
        const a = mine.split("\n");
        const b = theirs.split("\n");
        let i = 0;
        while (i < a.length && i < b.length && a[i] === b[i]) i++;
        print(`DIFFERS ${name}: tree line ${i + 1}\n  spec : ${maybeRepr(a[i])}\n  julia: ${maybeRepr(b[i])}`);
      } else {
        print(`DIFFERS ${name}: diagnostics\n  spec : ${pyValue(diagValue(mineD))}\n  julia: ${pyValue(diagValue(theirsD))}`);
      }
    } else {
      print(`DIFFERS ${name}`);
    }
  }
  const checked = sources.length - fixed;
  print(`${checked - bad} of ${checked} agree` + (fixed ? `; ${fixed} more differ only where a ' follows a closing quote (#47), and were set aside` : ""));
  return bad;
}

/** Python's `int(text)`, or an Exit as its ValueError would end the run. */
function int(text: string | undefined): number {
  if (text === undefined || !/^\s*[-+]?\d+\s*$/.test(text)) throw new Exit(`error: not a whole number: ${text}`);
  return Number.parseInt(text, 10);
}

/** Python's code-point order on strings. */
const byCodePoint = (a: string, b: string) => {
  const x = [...a];
  const y = [...b];
  for (let i = 0; i < Math.min(x.length, y.length); i++) {
    const d = (x[i]?.codePointAt(0) ?? 0) - (y[i]?.codePointAt(0) ?? 0);
    if (d) return d;
  }
  return x.length - y.length;
};

/** `glob.glob(DIR + "/**" + "/*.jl", recursive=True)`, sorted: the `.jl` files under DIR, hidden ones left out. */
export function corpusFiles(dir: string): string[] {
  const out: string[] = [];
  const walk = (d: string) => {
    for (const e of readdirSync(d, { withFileTypes: true })) {
      if (e.name.startsWith(".")) continue;
      const path = `${d}/${e.name}`;
      if (e.isDirectory() || (e.isSymbolicLink() && existsSync(`${path}/.`))) walk(path);
      else if (e.name.endsWith(".jl")) out.push(path);
    }
  };
  if (existsSync(dir)) walk(dir);
  return out.sort(byCodePoint);
}

const utf8 = (s: string) => new TextEncoder().encode(s);

export function main(argv: string[]): number {
  try {
    const verbose = argv.includes("-v");
    const args = argv.filter((a) => a !== "-v");
    if (args[0] === "--text") {
      const texts = args.slice(1);
      const sources = texts.map(utf8);
      return compare(texts.map(pyRepr), sources, juliaParse(sources), verbose) ? 1 : 0;
    }
    if (args[0] === "--fuzz") {
      const texts = fuzzTexts(int(args[1]), int(args[2]));
      const sources = texts.map(utf8);
      return compare(texts.map(pyRepr), sources, juliaParse(sources), verbose) ? 1 : 0;
    }
    let paths: string[];
    if (args[0] === "--corpus") {
      paths = corpusFiles(`${ROOT}/tests/conformance/parse`);
      const part = args[1];
      if (part !== undefined) paths = paths.filter((p) => p.includes(part));
    } else {
      paths = args;
    }
    const sources = paths.map((p) => new Uint8Array(readFileSync(p)));
    return compare(
      paths.map((p) => relative(ROOT, resolve(p))),
      sources,
      paths.map(expectedOf),
      verbose,
    )
      ? 1
      : 0;
  } catch (e) {
    if (e instanceof Exit) {
      console.error(e.message);
      return e.status;
    }
    throw e;
  }
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
