/**
 * Compares the lexer's spec, evaluated by antt, with Julia's own lexer (ported from
 * `tools/python/spec_lex.py`, #829, #1819). Run tools/shell/spec_check.sh first: this uses the project
 * that it sets up under build/specdev (`lib/antt.ts`).
 *
 *     bun tools/typescript/src/spec_lex.ts [--binary] FILE...                   each file against Julia
 *     bun tools/typescript/src/spec_lex.ts [--binary] --fuzz N SEED [ALPHABET]  N random texts, ASCII unless
 *                                                                               ALPHABET says otherwise
 *     bun tools/typescript/src/spec_lex.ts --fuzz N SEED bidi                   texts of bidirectional
 *                                                                               controls and what opens
 *                                                                               and ends literals (#43)
 *     bun tools/typescript/src/spec_lex.ts --utf8 N SEED                        decoding alone, on N random
 *                                                                               byte strings
 *
 * `--binary` runs the compiled lexer (`bazel build //tests/conformance/lexer:lex_unproved` first) in
 * place of evaluating the spec with antt. It is proved to give what the spec gives, and is far faster,
 * so it suits large fuzzing runs.
 *
 * The random texts are drawn from Python's `random.Random(SEED)` (`lib/pyrandom.ts`), in the Python
 * tool's order, so a seed gives the texts it gave. Two ADR 0001 cases are set aside, as the Python tool
 * set them aside: a text on which Julia's lexer throws (case 0001, an overlong encoding after a word),
 * and a `'` right after a literal's closing delimiter or a suffixed adjoint (case 0002, #47 and #370).
 */
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { AnttError, anttNf } from "../lib/antt.ts";
import { cratePath } from "../lib/crate_dirs.ts";
import { juliaTokenName } from "../lib/julia_names.ts";
import { pyBytesRepr, pyValue, tuple } from "../lib/pyrepr.ts";
import { PyRandom } from "../lib/pyrandom.ts";
import { juliaCommand, pyStrip, rattleVariants, referenceJuliaProblem, ROOT, SPACE } from "../lib/toolkit.ts";

/** A token as Julia 1.14 names it, and its length in bytes. */
export type Named = [string, number];

/** A tool's way out: the message (as Python's `sys.exit(text)` prints it) and the status. */
export class Exit extends Error {
  constructor(
    message: string,
    readonly status = 1,
  ) {
    super(message);
  }
}

/** Tokens (kind, code point, length) over a text, as Julia 1.14 names them (`juliaTokenName`). */
export function named(text: number[], tokens: [string, number, number][]): Named[] {
  const out: Named[] = [];
  let at = 0;
  for (const [k, p, n] of tokens) {
    out.push([juliaTokenName(k, p, Uint8Array.from(text.slice(at, at + n))), n]);
    at += n;
  }
  return out;
}

const D = "\\p{Nd}";
const W = "[\\p{L}\\p{N}_]";

function nf(lines: string[], names: string[]): string[] {
  try {
    return anttNf(lines, names);
  } catch (e) {
    if (e instanceof AnttError) throw new Exit(e.message);
    throw e;
  }
}

export function specTokens(texts: number[][]): Named[][] {
  const lines = ["from Rattle.lexer.specs.Lex use lex", "from Rattle.lexer.types use token-Token as Token", "from std.List use List, [], ◌∷◌", ""];
  texts.forEach((text, i) => {
    const items = text.join(", ");
    lines.push(`t${i} : List Token`, `t${i} = lex ` + (text.length ? `[ ${items} ]` : "[]"), "");
  });
  const outs = nf(lines, texts.map((_, i) => `t${i}`));
  const token = new RegExp(`kind = Rattle\\.lexer\\.types\\.(${W}+)(?: (${D}+))?; length = (${D}+)`, "gu");
  return texts.map((text, i) => named(text, [...(outs[i] ?? "").matchAll(token)].map((m) => [m[1] ?? "", Number(m[2] || 0), Number(m[3])])));
}

export function binaryTokens(texts: number[][]): Named[][] {
  const lexer = join(ROOT, "bazel-bin/tests/conformance/lexer/lex_unproved");
  const kinds = rattleVariants(join(ROOT, cratePath("lexer"), "src/token.rt"), "Kind");
  return texts.map((text) => {
    const run = spawnSync(lexer, [], { input: Uint8Array.from(text), maxBuffer: 1 << 30 });
    if (run.error !== undefined || run.status !== 0) throw new Error(`${lexer} failed (${run.status}): ${run.error?.message ?? run.stderr}`);
    const rows = new TextDecoder("utf-8", { fatal: true })
      .decode(run.stdout)
      .split("\n")
      .filter((l) => l)
      .map((l) => l.split("\t").map(Number) as [number, number, number]);
    return named(
      text,
      rows.map(([k, p, n]): [string, number, number] => [kinds[k] ?? "", p, n]),
    );
  });
}

export const DUMP = [
  "",
  "const T = Base.JuliaSyntax.Tokenize",
  "for path in ARGS",
  "    text = read(path, String)",
  "    tokens = try",
  "        collect(T.tokenize(text))",
  "    catch e",
  "        # Julia 1.13.5 threw on a word followed by an overlong encoding (#40, fixed in 1.14). Such texts are set aside.",
  "        e isa Base.InvalidCharError || (println(stderr, \"on \", repr(text), \": \", sprint(showerror, e)); exit(1))",
  "        print(\"CRASH\\n\")",
  "        continue",
  "    end",
  "    for t in tokens",
  "        k = Base.JuliaSyntax.kind(t)",
  "        k == Base.JuliaSyntax.K\"EndMarker\" && continue",
  "        print(k, '\\t', t.endbyte - t.startbyte + 1, '\\x1e')",
  "    end",
  "    println()",
  "end",
  "",
].join("\n");

/** Stop unless the Julia that would run is the reference one: this compares with its answers. */
export function requireReferenceJulia(): void {
  const problem = referenceJuliaProblem();
  if (problem !== null) throw new Exit(problem);
}

/** Each text written to a file of its own, in a directory removed after `f`. */
function withFiles<T>(texts: number[][], suffix: string, script: [string, string], f: (dir: string, paths: string[]) => T): T {
  const dir = mkdtempSync(join(tmpdir(), "spec_lex-"));
  try {
    const paths = texts.map((text, i) => {
      const path = join(dir, `${i}${suffix}`);
      writeFileSync(path, Uint8Array.from(text));
      return path;
    });
    writeFileSync(join(dir, script[0]), script[1]);
    return f(dir, paths);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

/** What Julia's lexer gives for each text, as `[name, length]`s, or null where it throws. */
export function juliaTokens(texts: number[][]): (Named[] | null)[] {
  requireReferenceJulia();
  const out = withFiles(texts, ".jl", ["dump.jl", DUMP], (dir, paths) => {
    const [cmd = "", ...args] = juliaCommand(join(dir, "dump.jl"), ...paths);
    const run = spawnSync(cmd, args, { encoding: "utf8", maxBuffer: 1 << 30 });
    if (run.status !== 0) {
      throw new Exit("Julia's lexer failed:\n" + run.stderr.replace(/\r\n?/g, "\n").split("\n").slice(0, 12).join("\n"));
    }
    return run.stdout.replace(/\r\n?/g, "\n");
  });
  return out
    .split("\n")
    .slice(0, texts.length)
    .map((line) =>
      line === "CRASH"
        ? null
        : line
            .split("\x1e")
            .filter((a) => a)
            .map((a): Named => [a.split("\t")[0] ?? "", Number(a.split("\t")[1])]),
    );
}

const CLOSERS = new Set(['"', '"""', "`", "```"]);

/**
 * Where Julia's tokens have a `'` right after a literal's closing delimiter, or after a suffixed
 * adjoint: there its lexer opens a character, and the spec has the adjoint operator instead (#47 and
 * #370, ADR 0001 cases 0002 and 0003). In code a delimiter is only followed directly by a `'` when it
 * closes a literal.
 */
export function primeAfterCloser(tokens: Named[], text: number[] = []): number | null {
  let at = 0;
  for (let i = 1; i < tokens.length; i++) {
    const [prevName, prevLength] = tokens[i - 1] as Named;
    at += prevLength;
    const before = text.slice(Math.max(0, at - prevLength), at);
    const suffixedPrime = prevName === "Operator" && before[0] === 0x27;
    if ((CLOSERS.has(prevName) || suffixedPrime) && tokens[i]?.[0] === "'") return i;
  }
  return null;
}

const same = (a: Named[], b: Named[]) => a.length === b.length && a.every((x, i) => x[0] === b[i]?.[0] && x[1] === b[i]?.[1]);

/** Where two token lists first differ (`toolkit.first_difference`'s index). */
function firstDifference(a: Named[], b: Named[]): number {
  const n = Math.min(a.length, b.length);
  for (let i = 0; i < n; i++) if (a[i]?.[0] !== b[i]?.[0] || a[i]?.[1] !== b[i]?.[1]) return i;
  return n;
}

const shown = (ts: Named[]) => pyValue(ts.map(([k, n]) => tuple(k, n)));

/** Compares the spec's (or the binary's) tokens with Julia's for each text, printing each difference; the number that differ. */
export function compare(texts: number[][], binary: boolean, print: (line: string) => void = console.log): number {
  let bad = 0;
  let crashed = 0;
  let fixed = 0;
  const mineAll = (binary ? binaryTokens : specTokens)(texts);
  const theirsAll = juliaTokens(texts);
  const n = Math.min(texts.length, mineAll.length, theirsAll.length);
  for (let i = 0; i < n; i++) {
    const text = texts[i] as number[];
    const mine = mineAll[i] as Named[];
    const theirs = theirsAll[i];
    if (theirs === null || theirs === undefined) {
      crashed += 1;
      continue;
    }
    const at = primeAfterCloser(theirs, text);
    const adjoint = at !== null && at < mine.length && ((mine[at]?.[0] === "'" && mine[at]?.[1] === 1) || mine[at]?.[0] === "Operator");
    if (at !== null && same(mine.slice(0, at), theirs.slice(0, at)) && adjoint) {
      // Set aside: the tokens agree up to the `'`, and the spec reads it as the adjoint (with a suffix,
      // an `Operator`).
      fixed += 1;
      continue;
    }
    if (!same(mine, theirs)) {
      bad += 1;
      const d = firstDifference(mine, theirs);
      const offset = theirs.slice(0, d).reduce((s, [, len]) => s + len, 0);
      print(`DIFFERS at token ${d}, byte ${offset}: ${pyBytesRepr(text.slice(Math.max(0, offset - 10), offset + 12))}`);
      print(`  spec : ${shown(mine.slice(d, d + 3))}`);
      print(`  julia: ${shown(theirs.slice(d, d + 3))}`);
    }
  }
  const checked = texts.length - crashed - fixed;
  print(
    `${checked - bad} of ${checked} agree` +
      (crashed ? `, and Julia's lexer crashed on ${crashed} more` : "") +
      (fixed ? `; ${fixed} more were set aside for a ' after a closing delimiter or a suffixed adjoint (#47, #370), and agree up to it` : ""),
  );
  return bad;
}

export const CHARS = [
  "",
  "for path in ARGS",
  "    for c in read(path, String)",
  "        print(ncodeunits(c), ' ', isvalid(c) ? 1 : 0, ' ', isvalid(c) ? Int(c) : 0, '\\x1e')",
  "    end",
  "    println()",
  "end",
  "",
].join("\n");

/** Compares the UTF-8 spec's `decode` with Julia's characters on each byte string; the number that differ. */
export function compareUtf8(texts: number[][], print: (line: string) => void = console.log): number {
  requireReferenceJulia();
  const lines = [
    "from Rattle.utf8.specs use decode",
    "from Rattle.utf8.types use Decoded",
    "from Prim.Native.Nat use suc, zero, ℕ, ◌-◌",
    "from native.List use drop, length",
    "from std.List use List, [], ◌∷◌",
    "",
    "chars : ℕ → List ℕ → List Decoded",
    "chars zero text = []",
    "chars (suc fuel) [] = []",
    "chars (suc fuel) (c ∷ rest) = let d = decode c rest in d ∷ chars fuel (drop (d.width - 1) rest)",
    "",
  ];
  texts.forEach((text, i) => {
    const items = text.join(", ");
    lines.push(`t${i} : List Decoded`, `t${i} = chars ${text.length} ` + (text.length ? `[ ${items} ]` : "[]"), "");
  });
  const specOuts = nf(lines, texts.map((_, i) => `t${i}`));
  const out = withFiles(texts, ".bin", ["chars.jl", CHARS], (dir, paths) => {
    const [cmd = "", ...args] = juliaCommand(join(dir, "chars.jl"), ...paths);
    const run = spawnSync(cmd, args, { encoding: "utf8", maxBuffer: 1 << 30 });
    if (run.status !== 0) throw new Error(`Julia failed (${run.status}): ${run.stderr}`);
    return run.stdout.replace(/\r\n?/g, "\n");
  });
  const blank = new RegExp(`^${SPACE}*$`, "u");
  const split = new RegExp(`${SPACE}+`, "u");
  const theirs = out
    .split("\n")
    .slice(0, texts.length)
    .map((line) =>
      line
        .split("\x1e")
        .filter((a) => !blank.test(a))
        .map((a) => pyStrip(a).split(split).map(Number)),
    );
  const decoded = new RegExp(`width = (${D}+); valid = std\\.Bool\\.(${W}+); point = (${D}+)`, "gu");
  let bad = 0;
  texts.forEach((text, i) => {
    const mine = [...(specOuts[i] ?? "").matchAll(decoded)].map((m) => [Number(m[1]), m[2] === "true" ? 1 : 0, m[2] === "true" ? Number(m[3]) : 0]);
    const want = theirs[i] ?? [];
    if (JSON.stringify(mine) !== JSON.stringify(want)) {
      bad += 1;
      const hex = text.map((b) => b.toString(16).padStart(2, "0")).join(" ");
      const list = (xs: number[][]) => pyValue(xs.map((x) => tuple(...x)));
      print(`DIFFERS: ${hex} \n  spec : ${list(mine)} \n  julia: ${list(want)}`);
    }
  });
  print(`${texts.length - bad} of ${texts.length} agree`);
  return bad;
}

/** Lead bytes of every form, both ends of the continuation range, and the edges of validity. */
const INTERESTING = [0x41, 0x7f, 0x80, 0x8f, 0x90, 0x9f, 0xa0, 0xbf, 0xc0, 0xc1, 0xc2, 0xdf, 0xe0, 0xed, 0xef, 0xf0, 0xf4, 0xf5, 0xf7, 0xf8, 0xff];

/** `--utf8`'s byte strings. */
export function utf8Texts(count: number, seed: number): number[][] {
  const rng = new PyRandom(seed);
  return Array.from({ length: count }, () => Array.from({ length: rng.randint(0, 16) }, () => (rng.random() < 0.7 ? rng.choice(INTERESTING) : rng.randrange(256))));
}

// Pieces for `--fuzz N SEED bidi` (#43): the nine bidirectional controls that Julia's lexer counts (and
// the code points beside them, which it doesn't), with what opens and ends a literal, a chunk or a block
// comment: quotes of each kind, `raw`, `$(` and `)`, a `\` before a line break, LF, CR and CR LF.
const BIDI = ["\u202a", "\u202b", "\u202c", "\u202d", "\u202e", "\u2066", "\u2067", "\u2068", "\u2069"];
const BIDI_PIECES = [...BIDI, ...BIDI, ...BIDI, "\u2029", "\u202f", "\u2065", "\u206a", '"', '"""', "`", "```", "'", "raw", "#=", "=#", "#", "\\", "\n", "\r", "\r\n", "$", "$(", ")", "x", " ", "a"];

const utf8 = (s: string) => [...Buffer.from(s, "utf8")];

/** `--fuzz N SEED bidi`'s texts. */
export function bidiTexts(count: number, seed: number): number[][] {
  const rng = new PyRandom(seed);
  return Array.from({ length: count }, () => utf8(Array.from({ length: rng.randint(0, 16) }, () => rng.choice(BIDI_PIECES)).join("")));
}

const DEFAULT_ALPHABET = [...Buffer.from("ab_!xe \n\r\t#=-<>.:|&+*/\\^%$~?@,;()[]{}" + "ifendo", "latin1")];

/** `--fuzz N SEED [ALPHABET]`'s texts: `hex:` and hex digits give raw bytes; other text, characters. */
export function fuzzTexts(count: number, seed: number, given?: string): number[][] {
  const rng = new PyRandom(seed);
  if (given && !given.startsWith("hex:")) {
    // Characters, not bytes, so that a character outside ASCII stays whole.
    const chars = [...given];
    return Array.from({ length: count }, () => utf8(Array.from({ length: rng.randint(0, 24) }, () => rng.choice(chars)).join("")));
  }
  const alphabet = given ? [...Buffer.from(given.slice(4), "hex")] : DEFAULT_ALPHABET;
  return Array.from({ length: count }, () => Array.from({ length: rng.randint(0, 24) }, () => rng.choice(alphabet)));
}

/** Python's `int(text)`, or an Exit as its ValueError would end the run. */
function int(text: string | undefined): number {
  if (text === undefined || !/^\s*[-+]?\d+\s*$/.test(text)) throw new Exit(`error: not a whole number: ${text}`);
  return Number.parseInt(text, 10);
}

export function main(argv: string[]): number {
  try {
    let args = argv;
    const binary = args[0] === "--binary";
    if (binary) args = args.slice(1);
    if (args.length === 0) throw new Exit("usage: spec_lex.ts [--binary] FILE... | [--binary] --fuzz N SEED [ALPHABET|bidi] | --utf8 N SEED", 2);
    if (args[0] === "--utf8") return compareUtf8(utf8Texts(int(args[1]), int(args[2]))) ? 1 : 0;
    if (args[0] === "--fuzz" && args[3] === "bidi") return compare(bidiTexts(int(args[1]), int(args[2])), binary) ? 1 : 0;
    if (args[0] === "--fuzz") return compare(fuzzTexts(int(args[1]), int(args[2]), args[3]), binary) ? 1 : 0;
    return compare(
      args.map((p) => [...readFileSync(p)]),
      binary,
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
