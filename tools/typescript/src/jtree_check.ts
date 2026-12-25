/**
 * The printer's round trip against Julia (#748; ported from `tools/python/jtree_check.py`, #829, #1818):
 * trees are generated, printed as source with a drawn layout (`lib/jtree.ts`'s `source`), parsed by
 * JuliaSyntax (`tools/julia/jtree_parse.jl`), and each tree Julia gives must be the one printed, leaf
 * kinds and all.
 *
 *     bun tools/typescript/src/jtree_check.ts                     2000 programs, seed 1
 *     bun tools/typescript/src/jtree_check.ts --count 20000 --seed 7
 *
 * The generated trees cover what the program generators write: literals and names; binary, chained and
 * prefix calls; comparisons; `&&`, `||` and `?`; calls, of operators by name too, with keyword arguments,
 * splats and `&x`; tuples; indexing; blocks in brackets; juxtaposition; and as statements, assignments,
 * destructuring, `op=`, `if`/`elseif`/`else`, `while`, `for` over several iterations, `outer` ones and
 * patterns, `let`, `local`, `global`, `begin`, and function definitions, their parameters typed, with
 * defaults and `...`; at the top level, on lines and after `;`. A mismatch prints the tree, the source
 * and what Julia read, and the run fails.
 *
 * `--rattle` checks syntax_treeform's printer (`source`, #755 layer 4), proved equal to its spec, the
 * same way: each tree, with no layout drawn, goes through its driver, which prints it and parses what it
 * printed with Verne's parser (`passes`). The source must be jtree's (`source(tree)`), JuliaSyntax must
 * read it back as the tree, and Verne's parser must agree.
 *
 *     bun tools/typescript/src/jtree_check.ts --rattle --count 2000 --seed 1
 *
 * `--emit` prints the generated trees, one on a line, and runs nothing (the Python template tests read
 * them, `jtree_testdata/random_trees.txt`).
 *
 * The trees and layouts are drawn from Python's `random.Random(seed)` (`lib/pyrandom.ts`), in the order
 * the Python tool drew them, so a seed gives the programs it gave.
 */
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import { cratePath } from "../lib/crate_dirs.ts";
import { Leaf, Node, oneLine, source, type Tree, write } from "../lib/jtree.ts";
import { PyRandom } from "../lib/pyrandom.ts";
import { JULIA, juliaCommand, juliaVersion, pyStrip, referenceJulia, ROOT, splitLines } from "../lib/toolkit.ts";

const NAMES = ["a", "b", "x", "y", "z"];
const BINARY = ["+", "-", "*", "/", "%", "^", "&", "|", "÷", "⊻", "<<", ">>", ">>>", "//", ":"];
const COMPARE = ["==", "!=", "<", "<=", ">", ">=", "===", "!==", "≤", "≠"];

const ident = (name: string) => new Leaf(name, "Identifier");
const pick = <T>(xs: T[], i: number): T => xs[i] as T;
const times = <T>(n: number, f: () => T): T[] => Array.from({ length: n }, f);

/**
 * Random trees, drawn from one stream. Python builds a list's every element before it indexes it
 * (`[a(), b()][draw(1)]`), so such choices here build them all too, in order, and then draw.
 */
export class Gen {
  constructor(readonly rng: PyRandom) {}

  draw = (top: number): number => this.rng.randint(0, top);

  leaf(): Leaf {
    const k = this.draw(5);
    if (k <= 1) return ident(pick(NAMES, this.draw(NAMES.length - 1)));
    if (k === 2) return new Leaf(String(this.draw(9)), "Integer");
    if (k === 3) return new Leaf("-" + String(1 + this.draw(8)), "Integer");
    if (k === 4) return new Leaf(pick(["1.5", "0.25", "2.0", "-0.0", "1.0e300", "5.0e-5"], this.draw(5)), "Float");
    return new Leaf(pick(["true", "false"], this.draw(1)), "Bool");
  }

  expr(depth: number): Tree {
    if (depth <= 0) return this.leaf();
    const k = this.draw(14);
    const d = depth - 1;
    if (k <= 2) return this.leaf();
    if (k === 11) {
      // An operator called by its name: with one argument, `+` and `-` would be prefix calls.
      const op = pick(["+", "-", "*", "|", "%"], this.draw(4));
      const n = op === "+" || op === "-" ? 2 + this.draw(1) : this.draw(3);
      return new Node("call", [ident(op), ...times(n, () => this.expr(d))]);
    }
    if (k === 12) return new Node("block-p", times(1 + this.draw(2), () => this.item(d)));
    if (k === 13) {
      const choices = [ident("x"), new Node("tuple-p", [this.expr(d), this.expr(d)]), new Node("call-i", [this.leaf(), ident(":"), this.leaf()])];
      const base = pick(choices, this.draw(2));
      // An index is a leaf or a call on leaves: `begin` in one means the first index, not a block.
      const index = () => (this.draw(1) ? new Node("call-i", [this.leaf(), ident("-"), this.leaf()]) : this.leaf());
      return new Node("ref", [base, ...times(1 + this.draw(1), index)]);
    }
    if (k === 14) return new Node("block", times(this.draw(2), () => this.item(d)));
    if (k === 3) {
      const op = pick(BINARY, this.draw(BINARY.length - 1));
      return new Node("call-i", [this.expr(d), ident(op), this.expr(d)]);
    }
    if (k === 4) {
      const op = pick(["+", "*"], this.draw(1));
      return new Node("call-i", [this.expr(d), ident(op), this.expr(d), this.expr(d)]);
    }
    if (k === 5) {
      let x = this.expr(d);
      // A prefix call on a tuple has no source (`-(a, b)` is a call): bracket it as a call's argument.
      if (x instanceof Node && x.head.startsWith("tuple-p")) x = new Node("call", [ident("f"), x]);
      return new Node("call-pre", [ident(pick(["-", "!"], this.draw(1))), x]);
    }
    if (k === 6) {
      const n = 1 + this.draw(1);
      const parts: Tree[] = [this.expr(d)];
      for (let i = 0; i < n; i++) {
        const op = ident(pick(COMPARE, this.draw(COMPARE.length - 1)));
        parts.push(op, this.expr(d));
      }
      return n > 1 ? new Node("comparison", parts) : new Node("call-i", parts);
    }
    if (k === 7) {
      const head = pick(["&&", "||"], this.draw(1));
      return new Node(head, [this.expr(d), this.expr(d)]);
    }
    if (k === 8) return new Node("?", [this.expr(d), this.expr(d), this.expr(d)]);
    if (k === 9) {
      const args = times(this.draw(2), () => this.expr(d));
      if (this.draw(3) === 0) {
        const at = this.draw(args.length);
        args.splice(at, 0, new Node("=", [ident("k"), this.expr(d)]));
      }
      if (this.draw(5) === 0) {
        const at = this.draw(args.length);
        args.splice(at, 0, new Node("&", [ident("x")]));
      }
      if (this.draw(4) === 0) args.push(new Node("...", [this.expr(d)]));
      if (this.draw(3) === 0) {
        const choices: Tree[][] = [[], [new Node("=", [ident("k"), this.expr(d)])], [ident("x"), new Node("=", [ident("y"), this.expr(d)])]];
        args.push(new Node("parameters", pick(choices, this.draw(2))));
      }
      const f = ident(pick(["f", "g"], this.draw(1)));
      return new Node("call", [f, ...args]);
    }
    const n = this.draw(2);
    const items = times(n, () => this.expr(d));
    if (n === 1) return new Node("tuple-p-,", items);
    if (this.draw(3) === 0) {
      // Juxtaposition: a number before a name (some that would join it, as `0x` and `3e`) or any
      // expression, bracketed where it needs to be.
      const name = pick([...NAMES, "e", "f", "e1", "xx"], this.draw(NAMES.length + 3));
      const number = new Leaf(String(this.draw(9)), "Integer");
      return new Node("juxtapose", [number, this.draw(1) ? ident(name) : this.expr(d)]);
    }
    return new Node("tuple-p", items);
  }

  /** A block's child inside an expression: an expression, or an assignment. */
  item(depth: number): Tree {
    if (this.draw(3) === 0) {
      const name = this.name();
      return new Node("=", [name, this.expr(depth)]);
    }
    return this.expr(depth);
  }

  name(): Leaf {
    return ident(pick(NAMES, this.draw(NAMES.length - 1)));
  }

  /** What a destructuring assigns to: names, or names and a nested pattern. */
  pattern(): Node {
    const inner = [this.name(), new Node("tuple-p", [this.name(), this.name()]), new Node("tuple-p-,", [this.name()])];
    const name = this.name();
    return new Node("tuple", [name, pick(inner, this.draw(2))]);
  }

  block(depth: number): Node {
    return new Node("block", times(this.draw(3), () => this.stmt(depth)));
  }

  iteration(): Node {
    const vars = [this.name(), new Node("outer", [this.name()]), new Node("tuple-p", [this.name(), this.name()])];
    const v = pick(vars, this.draw(2));
    const overs = [new Node("call-i", [new Leaf("1", "Integer"), ident(":"), new Leaf(String(this.draw(5)), "Integer")]), this.expr(2)];
    return new Node("in", [v, pick(overs, this.draw(1))]);
  }

  parameter(): Tree {
    const types = [ident("Int"), new Node("curly", [ident("Union"), ident("Int"), ident("Bool")])];
    let p: Tree = this.name();
    if (this.draw(1)) p = new Node("::-i", [p, pick(types, this.draw(1))]);
    return this.draw(3) === 0 ? new Node("=", [p, this.expr(1)]) : p;
  }

  definition(depth: number): Node {
    const params = times(this.draw(2), () => this.parameter());
    if (this.draw(3) === 0) params.push(new Node("...", [this.draw(1) ? this.name() : new Node("::-i", [this.name(), ident("Int")])]));
    const sig = new Node("call", [ident(pick(["f", "g"], this.draw(1))), ...params]);
    if (this.draw(1)) return new Node("function-=", [sig, this.expr(2)]);
    const body = this.block(depth);
    return new Node("function", [sig, new Node("block", [...body.children, new Node("return", [this.expr(2)])])]);
  }

  stmt(depth: number): Tree {
    const k = this.draw(11);
    const d = depth - 1;
    if (k === 0 || depth <= 0) {
      const name = ident(pick(NAMES, this.draw(NAMES.length - 1)));
      return new Node("=", [name, this.expr(2)]);
    }
    if (k === 8) {
      const pat = this.pattern();
      return new Node("=", [pat, this.expr(2)]);
    }
    if (k === 9) {
      const word = pick(["local", "global"], this.draw(1));
      const a = [this.name()];
      const b = [this.name(), this.name()];
      const n1 = this.name();
      const c = [new Node("=", [n1, this.expr(2)])];
      const p1 = this.pattern();
      const e = [new Node("=", [p1, this.expr(2)])];
      return new Node(word, pick<Tree[]>([a, b, c, e], this.draw(3)));
    }
    if (k === 10) {
      const binds = times(this.draw(2), (): Tree => {
        if (this.draw(1)) return this.name();
        const name = this.name();
        return new Node("=", [name, this.expr(1)]);
      });
      return new Node("let", [new Node("block", binds), this.block(d)]);
    }
    if (k === 11) return this.definition(d);
    if (k === 1) {
      const name = ident(pick(NAMES, this.draw(NAMES.length - 1)));
      const op = ident(pick(["+", "-", "*"], this.draw(2)));
      return new Node("op=", [name, op, this.expr(2)]);
    }
    if (k === 2) {
      const parts: Tree[] = [this.item(2), this.block(d)];
      if (this.draw(1) === 0) {
        if (this.draw(1) === 0) {
          const cond = this.item(2);
          parts.push(new Node("elseif", [cond, this.block(d)]));
        } else parts.push(this.block(d));
      }
      return new Node("if", parts);
    }
    if (k === 3) {
      const cond = this.item(2);
      return new Node("while", [cond, this.block(d)]);
    }
    if (k === 4) {
      const it = new Node("iteration", times(1 + this.draw(1), () => this.iteration()));
      return new Node("for", [it, this.block(d)]);
    }
    if (k === 5) return this.block(d);
    return this.expr(3);
  }

  program(): Node {
    // Each line of the top level, one statement or several after `;`, which the tree shows.
    const lines = times(1 + this.draw(2), () => times(1 + (this.draw(3) === 0 ? 1 : 0), () => this.stmt(2)));
    return new Node(
      "toplevel",
      lines.map((x) => (x.length === 1 ? (x[0] as Tree) : new Node("toplevel-;", x))),
    );
  }
}

/** Python's `repr` of a string, as the report shows a source. */
export function pyRepr(s: string): string {
  const quote = s.includes("'") && !s.includes('"') ? '"' : "'";
  let out = quote;
  for (const ch of s) {
    const c = ch.codePointAt(0) ?? 0;
    if (ch === "\\" || ch === quote) out += `\\${ch}`;
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else if (c < 0x20 || c === 0x7f) out += `\\x${c.toString(16).padStart(2, "0")}`;
    else if (!/^[\p{L}\p{M}\p{N}\p{P}\p{S}]$/u.test(ch) && ch !== " ") {
      out += c < 0x100 ? `\\x${c.toString(16).padStart(2, "0")}` : c < 0x10000 ? `\\u${c.toString(16).padStart(4, "0")}` : `\\U${c.toString(16).padStart(8, "0")}`;
    } else out += ch;
  }
  return out + quote;
}

const hex = (s: string) => Buffer.from(s, "utf8").toString("hex");
const cpLength = (s: string) => [...s].length;

/** The tree JuliaSyntax reads from each source, on one line (`jtree_parse.jl`). */
export function juliaReads(sources: string[]): string[] {
  const feed = sources.map((s) => hex(s) + "\n").join("");
  const [cmd = "", ...args] = juliaCommand(join(ROOT, "tools", "julia", "jtree_parse.jl"));
  const run = spawnSync(cmd, args, { input: feed, encoding: "utf8", maxBuffer: 1 << 30 });
  if (run.error !== undefined || run.status !== 0) throw new Error(`julia failed (${run.status}): ${run.stderr}`);
  return splitLines(run.stdout.replace(/\r\n?/g, "\n"));
}

/** The Rattle printer's answer for each tree: [its source or null, whether Verne's parser agrees]. */
function rattlePrints(trees: Tree[]): [string | null, boolean][] | string {
  const pkg = cratePath("syntax_treeform");
  const label = `//${pkg}/driver:syntax_treeform_driver_unproved`;
  const built = spawnSync("bazel", ["build", label], { cwd: ROOT, encoding: "utf8", maxBuffer: 1 << 30 });
  if (built.status !== 0) return `error: building ${label} failed:\n${(built.stderr ?? "").slice(-3000)}`;
  const binary = join(ROOT, "bazel-bin", pkg, "driver", "syntax_treeform_driver_unproved");
  const feed = trees.map((t) => hex(write(t)) + "\n").join("");
  const run = spawnSync(binary, [], { input: feed, maxBuffer: 1 << 30 });
  if (run.error !== undefined || run.status !== 0) throw new Error(`${binary} failed (${run.status})`);
  const out = new TextDecoder("utf-8", { fatal: true }).decode(run.stdout);
  return splitLines(out).map((row): [string | null, boolean] => {
    const words = pyStrip(row).split(/\s+/u);
    if (words[0] === "none" || words[0] === "notree") return [null, false];
    const text = new TextDecoder("utf-8", { fatal: true }).decode(Buffer.from(words[0] === "-" ? "" : (words[0] ?? ""), "hex"));
    return [text, words[1] === "pass"];
  });
}

/**
 * `src` without the spaces that begin its lines: jtree indents a block's lines from where it stands,
 * and the Rattle printer from the enclosing line (syntax_treeform's `specs/Source.antt`), which Julia
 * reads alike.
 */
const unindented = (src: string | null) => (src === null ? null : src.split("\n").map((l) => l.replace(/^ +/, "")).join("\n"));

function checkRattle(gen: Gen, count: number, seed: number): number {
  const trees = times(count, () => gen.program());
  const printed = rattlePrints(trees);
  if (typeof printed === "string") {
    console.error(printed);
    return 1;
  }
  const read = juliaReads(printed.map(([s]) => s ?? ""));
  const bad: [Tree, string | null, string][] = [];
  const n = Math.min(trees.length, printed.length, read.length);
  for (let i = 0; i < n; i++) {
    const t = trees[i] as Tree;
    const [s, ok] = printed[i] as [string | null, boolean];
    const got = read[i] as string;
    const want = source(t);
    if (unindented(s) !== unindented(want)) bad.push([t, s, `jtree prints ${pyRepr(want)}`]);
    else if (oneLine(t) !== got) bad.push([t, s, `julia reads ${got}`]);
    else if (!ok) bad.push([t, s, "Verne's parser reads another tree"]);
  }
  const out = [`jtree --rattle: ${count} programs (seed ${seed}): ${count - bad.length} printed as jtree does (up to indentation), read back by Julia and Verne; ${bad.length} differ`];
  for (const [t, s, why] of [...bad].sort((a, b) => cpLength(a[1] ?? "") - cpLength(b[1] ?? "")).slice(0, 5)) {
    out.push(`  tree:   ${oneLine(t)}\n  source: ${s === null ? "None" : pyRepr(s)}\n  ${why}\n`);
  }
  console.log(out.join("\n"));
  return bad.length ? 1 : 0;
}

const USAGE = "usage: jtree_check.ts [-h] [--count COUNT] [--seed SEED] [--rattle] [--emit]";

interface Args {
  count: number;
  seed: number;
  rattle: boolean;
  emit: boolean;
}

/** The command line, as argparse reads it: `--opt VALUE`, `--opt=VALUE`, and unique prefixes. */
export function parseArgs(argv: string[]): Args | string {
  const args: Args = { count: 2000, seed: 1, rattle: false, emit: false };
  const options = ["--help", "--count", "--seed", "--rattle", "--emit"];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (a === "-h") return "help";
    const eq = a.indexOf("=");
    const flag = a.startsWith("--") && eq >= 0 ? a.slice(0, eq) : a;
    const hits = a.startsWith("--") ? options.filter((o) => o.startsWith(flag)) : [];
    const opt = hits.includes(flag) ? flag : hits.length === 1 ? hits[0] : undefined;
    if (hits.length > 1 && opt === undefined) return `ambiguous option: ${flag} could match ${hits.join(", ")}`;
    if (opt === undefined) return `unrecognized arguments: ${argv.slice(i).join(" ")}`;
    if (opt === "--help") return "help";
    if (opt === "--rattle" || opt === "--emit") {
      if (eq >= 0) return `argument ${opt}: ignored explicit argument '${a.slice(eq + 1)}'`;
      if (opt === "--rattle") args.rattle = true;
      else args.emit = true;
      continue;
    }
    let value: string | undefined;
    if (eq >= 0) value = a.slice(eq + 1);
    else {
      value = argv[i + 1];
      if (value === undefined || (value.startsWith("-") && !/^-\d+$/.test(value))) return `argument ${opt}: expected one argument`;
      i++;
    }
    if (!/^\s*[-+]?\d+\s*$/.test(value)) return `argument ${opt}: invalid int value: '${value}'`;
    if (opt === "--count") args.count = Number.parseInt(value, 10);
    else args.seed = Number.parseInt(value, 10);
  }
  return args;
}

// Output goes through console.log and console.error, which wait for a pipe to take it: with
// process.stdout.write, process.exit can cut a long output short when a pipe reads it.
export function main(argv: string[]): number {
  const args = parseArgs(argv);
  if (args === "help") {
    console.log(USAGE + "\n\nThe printer's round trip against Julia (#748); see the head of tools/typescript/src/jtree_check.ts.");
    return 0;
  }
  if (typeof args === "string") {
    console.error(`${USAGE}\njtree_check.ts: error: ${args}`);
    return 2;
  }
  const gen = new Gen(new PyRandom(args.seed));
  if (args.emit) {
    console.log(times(args.count, () => oneLine(gen.program())).join("\n"));
    return 0;
  }
  const want = referenceJulia();
  const have = juliaVersion();
  if (have !== want) {
    console.error(`error: the reference is Julia ${want}, and \`${JULIA}\` is ${have === null ? "None" : have}`);
    return 1;
  }
  if (args.rattle) return checkRattle(gen, args.count, args.seed);
  const cases: [Tree, string][] = [];
  for (let i = 0; i < args.count; i++) {
    const tree = gen.program();
    cases.push([tree, source(tree, gen.draw)]);
  }
  const out = juliaReads(cases.map(([, s]) => s));
  const bad: [Tree, string, string][] = [];
  for (let i = 0; i < Math.min(cases.length, out.length); i++) {
    const [t, s] = cases[i] as [Tree, string];
    const got = out[i] as string;
    if (oneLine(t) !== got) bad.push([t, s, got]);
  }
  const lines = [`jtree: ${cases.length} programs (seed ${args.seed}): ${cases.length - bad.length} read back as printed, ${bad.length} differ`];
  for (const [t, s, got] of [...bad].sort((a, b) => cpLength(a[1]) - cpLength(b[1])).slice(0, 5)) {
    // the shortest say most
    lines.push(`  tree:   ${oneLine(t)}\n  source: ${pyRepr(s)}\n  julia:  ${got}\n`);
  }
  console.log(lines.join("\n"));
  return bad.length ? 1 : 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
