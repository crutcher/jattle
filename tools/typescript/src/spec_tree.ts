/**
 * Checks that the green trees Julia's parser gives are well formed by the spec (specs/Tree.antt)
 * (ported from `tools/python/spec_tree.py`, #829, #1889).
 *
 * Run tools/shell/spec_check.sh first: this uses the project that it sets up under build/specdev
 * (`lib/antt.ts`). Each `.green` file of the parse corpus is read back into postorder nodes and
 * `well_formed` is evaluated by antt, with the length of its source. A node's head doesn't take part,
 * so each gets `Block`.
 *
 *     bun tools/typescript/src/spec_tree.ts [FILE.green...]   the whole parse corpus if no file is given
 */
import { readFileSync, statSync } from "node:fs";
import { AnttError, anttNf } from "../lib/antt.ts";
import { Exit, pyGlob, pyStrip, ROOT, WORD } from "../lib/toolkit.ts";

/** A node in postorder: whether it is a leaf, its span and its number of descendants. */
export type Node = [boolean, number, number];

/** The nodes of a .green file's text in postorder. */
export function postorder(text: string, path = ""): Node[] {
  const lines = text
    .replace(/\r\n?/g, "\n")
    .split("\n")
    .filter((l) => l);
  const out: Node[] = [];
  let i = 0;
  const node = (): void => {
    if (i >= lines.length) throw new Exit(`error: ${path}: a node's children run past the end`);
    const fields = (lines[i] as string).replace(/^ +| +$/g, "").split("\t");
    i += 1;
    if (fields.length === 2) {
      out.push([true, Number.parseInt(fields[1] as string, 10), 0]);
      return;
    }
    const start = out.length;
    for (let c = 0; c < Number.parseInt(fields[2] as string, 10); c++) node();
    out.push([false, Number.parseInt(fields[1] as string, 10), out.length - start]);
  };
  node();
  if (i !== lines.length) throw new Exit(`error: ${path}: lines after the root's tree`);
  return out;
}

export const term = (nodes: Node[]) => `[ ${nodes.map(([leaf, span, descendants]) => `n ${leaf ? "true" : "false"} ${span} ${descendants}`).join(", ")} ]`;

const TRUE = new RegExp(`(?<!${WORD})true(?!${WORD})`, "u");

/** Checks each .green file, printing each that isn't well formed; the number that aren't. */
export function check(paths: string[], print: (line: string) => void = console.log): number {
  const lines = [
    "from Rattle.syntax.specs.Tree use well_formed",
    "from Rattle.syntax.types use Block, tree-Node as Node",
    "from Rattle.lexer.types use EndMarker",
    "from Prim.Native.Nat use ℕ",
    "from std.Bool use Bool, false, true",
    "from std.List use List, [], ◌∷◌",
    "",
    "n : Bool → ℕ → ℕ → Node",
    "n leaf span descendants = record { head = Block; flags = 0; span = span; descendants = descendants; leaf = leaf; orig = EndMarker }",
    "",
  ];
  paths.forEach((path, k) => {
    const size = statSync(`${path.slice(0, -".green".length)}.jl`).size;
    lines.push(`t${k} : Bool`, `t${k} = well_formed ${term(postorder(readFileSync(path, "utf8"), path))} ${size}`, "");
  });
  let outs: string[];
  try {
    outs = anttNf(
      lines,
      paths.map((_, k) => `t${k}`),
    );
  } catch (e) {
    if (e instanceof AnttError) throw new Exit(e.message);
    throw e;
  }
  let bad = 0;
  paths.forEach((path, k) => {
    const out = outs[k] ?? "";
    if (!TRUE.test(out)) {
      bad += 1;
      print(`NOT WELL FORMED: ${path} ${[...pyStrip(out)].slice(-200).join("")}`);
    }
  });
  print(`${paths.length - bad} of ${paths.length} trees are well formed`);
  return bad;
}

export function main(argv: string[]): number {
  try {
    const paths = argv.length ? argv : pyGlob(`${ROOT}/tests/conformance/parse`, ".green");
    return check(paths) ? 1 : 0;
  } catch (e) {
    if (e instanceof Exit) {
      console.error(e.message);
      return e.status;
    }
    throw e;
  }
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
