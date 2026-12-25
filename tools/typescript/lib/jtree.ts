/**
 * Julia syntax trees as data (#746, #747, #748; ported from `tools/python/jtree.py`, #829, #1818): the
 * form the tools share, JuliaSyntax's `SyntaxNode` S-expression, with each leaf's kind when it is known,
 * and the printer that writes a tree as Julia source with a drawn layout.
 *
 *     (call-i
 *       x::Identifier
 *       +::Identifier
 *       1::Integer)
 *
 * So far this port holds what `jtree_check.ts` needs: `Leaf`, `Node`, `write`, `oneLine` and `source`.
 * `tools/python/jtree.py` stays whole for difftest, with `read` and the templates (#829's exception for a
 * shared module). The printer's choices are drawn in the order the Python one draws them, so the same
 * draws give the same source, byte for byte: keep the two in step.
 */

export class Leaf {
  constructor(
    readonly text: string,
    readonly kind: string | null = null,
  ) {}
}

export class Node {
  constructor(
    readonly head: string,
    readonly children: readonly Tree[] = [],
  ) {}
}

export type Tree = Leaf | Node;

/** A tree the printer doesn't know how to write. */
export class PrintError extends Error {}

const leafText = (leaf: Leaf) => (leaf.kind === null ? leaf.text : `${leaf.text}::${leaf.kind}`);

/** The tree's lines, one node on each, the last of each node carrying its closing `)`. */
export function lines(tree: Tree, indent = 0): string[] {
  const pad = "  ".repeat(indent);
  if (tree instanceof Leaf) return [pad + leafText(tree)];
  const out = [pad + "(" + tree.head];
  for (const child of tree.children) out.push(...lines(child, indent + 1));
  out[out.length - 1] += ")";
  return out;
}

/** The tree in the one-node-per-line form, ending in a newline, as `tree.jl` writes it. */
export const write = (tree: Tree) => lines(tree).join("\n") + "\n";

// Python's whitespace, for `str.strip`.
const SPACE = String.raw`[\t\n\v\f\r\x1c-\x20\x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]`;
const STRIP = new RegExp(`^${SPACE}+|${SPACE}+$`, "gu");

/** The tree on one line, as JuliaSyntax shows it: the lines joined by single spaces. */
export const oneLine = (tree: Tree) =>
  lines(tree)
    .map((l) => l.replace(STRIP, ""))
    .join(" ");

// ---- Printing trees as source (#748)
//
// `source(tree, draw)` writes Julia source that JuliaSyntax parses back to `tree`. Parentheses around an
// expression don't appear in a tree, so the printer adds them where precedence needs them and, with
// `draw`, now and then where it doesn't. So do spaces around an infix operator. A few choices do show in
// the tree and belong to it, not to the layout: `;` between statements (`toplevel-;`), a tuple's
// parentheses (`tuple-p`), the short form of a function (`function-=`), and `-1` (a literal) against
// `-(1)` (`call-pre`).

/** Julia's binary operators by precedence, lowest first (JuliaSyntax's PREC_* order), right associativity marked. */
const LEVELS: [string[], boolean][] = [
  [["=>"], true],
  [["<|"], true],
  [["|>"], false],
  [[":"], false],
  [["+", "-", "|", "⊻", "++"], false],
  [["*", "/", "÷", "%", "&", "\\"], false],
  [["//"], false],
  [["<<", ">>", ">>>"], false],
  [["^"], true],
];
export const PREC = new Map<string, number>();
const RIGHT = new Set<string>();
LEVELS.forEach(([ops, right], n) => {
  for (const op of ops) {
    PREC.set(op, 20 + 2 * n);
    if (right) RIGHT.add(op);
  }
});
const NARY = new Set(["+", "*", "++", ":"]);
const COMPARISON = new Set(["==", "!=", "≠", "===", "!==", "<", "<=", "≤", ">", ">=", "≥", "<:", ">:", "in", "isa"]);
/** The operators that are prefix ones too: `+(a)` is a prefix call, and only `+(a, b)` a call by name. */
const PREFIX = new Set(["+", "-", "!", "~", "√", "&", "::", "<:", ">:"]);
const prec = (op: string) => {
  const p = PREC.get(op);
  if (p === undefined) throw new Error(`KeyError: '${op}'`);
  return p;
};
// Precedences of the forms that aren't binary calls. A prefix operator binds tighter than `*` and looser
// than `^` (`-x ^ 2` is `-(x ^ 2)`).
const [P_ASSIGN, P_COND, P_OR, P_AND, P_COMPARE, P_DECL, P_ATOM] = [1, 3, 5, 6, 7, 45, 50];
const P_UNARY = prec("^") - 1;
// `a + b...` splats the sum, and `a < b...` compares with a splat: `...` binds just under a range.
const P_SPLAT = prec(":") - 1;

export type Draw = (top: number) => number;
const never: Draw = () => 0;

/** A binary operator's precedence; a comparison's is the comparisons' level. */
const binPrec = (op: string) => (COMPARISON.has(op) ? P_COMPARE : prec(op));

// Python's string tests, on code points: `s[:1]`, `s[-1:]`, `x in "…"` (true for ""), `isalpha`.
const first = (s: string) => (s === "" ? "" : String.fromCodePoint(s.codePointAt(0) ?? 0));
const last = (s: string) => [...s].at(-1) ?? "";
const among = (ch: string, set: string) => set.includes(ch);
const ALPHA = /^\p{L}+$/u;
const isAlpha = (s: string) => ALPHA.test(s);
const opText = (t: Tree) => (t instanceof Leaf ? t.text : "");

/** The precedence of the form `t` prints as: the level an operand below it must reach unbracketed. */
function precOf(t: Tree): number {
  if (t instanceof Leaf) {
    // A negative number is a literal, but `-1 ^ 2` is `-(1 ^ 2)`: it binds like a unary minus.
    return t.text.startsWith("-") && (t.kind === "Integer" || t.kind === "Float") ? P_UNARY : P_ATOM;
  }
  const h = t.head;
  if (h === "=" || h === "op=") return P_ASSIGN;
  if (h === "?") return P_COND;
  if (h === "||") return P_OR;
  if (h === "&&") return P_AND;
  if (h === "comparison") return P_COMPARE;
  if (h === "call-i") return binPrec(opText(t.children[1] as Tree));
  if (h === "...") return P_SPLAT;
  // `4y ^ 2` is `4 * (y ^ 2)`: juxtaposition binds like a prefix operator, looser than `^`.
  if (h === "call-pre" || h === "juxtapose" || h === "&") return P_UNARY;
  if (h === "::-i") return P_DECL;
  if (h === "tuple") return 0;
  return P_ATOM;
}

/**
 * Source that JuliaSyntax parses to `tree`. `draw(n)` (0 to n) chooses the layout where it doesn't show
 * in the tree: spaces around operators, and parentheses that aren't needed.
 */
export const source = (tree: Tree, draw: Draw = never) => src(tree, draw);

/** `t` as an operand where the context needs precedence `need` (more than `need` if `strict`). */
function wrap(t: Tree, need: number, draw: Draw, strict = false): string {
  const p = precOf(t);
  const s = src(t, draw);
  if (p < need || (strict && p === need)) {
    if (p === 0) throw new PrintError("a bare tuple can't be bracketed without becoming `tuple-p`");
    return "(" + s + ")";
  }
  // Now and then a bracket that isn't needed: it doesn't show in the tree.
  if (p !== 0 && draw(7) === 7) return "(" + s + ")";
  return s;
}

/**
 * Spaces around an operator, or none. A word operator (`in`, `isa`) always has them, and so does `:`,
 * which needs them inside a `?`'s branches.
 */
const infix = (op: string, draw: Draw) => (isAlpha(op) || op === ":" || draw(1) === 0 ? ` ${op} ` : op);

const OPCHARS = "+-*/\\^%&|<>=!~:÷.";

/**
 * Operands with an infix operator between each two: spaced, or (drawn) not, unless an operand then
 * starts or ends with an operator's character, which would lex as one longer operator (`a--b`, `a<|(b)`).
 */
function joinInfix(ops: string[], parts: string[], draw: Draw): string {
  let out = parts[0] ?? "";
  ops.forEach((op, i) => {
    const x = parts[i + 1] ?? "";
    const tight = infix(op, draw) === op && !(among(first(x), OPCHARS) || among(last(out), OPCHARS));
    out += (tight ? op : ` ${op} `) + x;
  });
  return out;
}

const join = (parts: string[], sep = ", ") => parts.join(sep);

/**
 * A block's statements, indented, each on a line of its own or (drawn) after a `;`: a block's tree
 * doesn't show which, unlike the top level's.
 */
function blockLines(t: Tree, draw: Draw, indent: number): string {
  if (!(t instanceof Node) || t.head !== "block") throw new PrintError("expected a block");
  const pad = "    ".repeat(indent);
  let out = "";
  t.children.forEach((c, i) => {
    out += i === 0 ? pad : draw(1) ? "; " : "\n" + pad;
    out += stmt(c, draw, indent);
  });
  return out ? out + "\n" : "";
}

/** What an `if`, `elseif` or `while` tests: an assignment there is bracketed, or Julia refuses it. */
const condition = (t: Tree, draw: Draw) => wrap(t, P_ASSIGN + 1, draw);

/** One of a `for`'s specs, `x in xs`: written with `in`, `=` or `∈`, which the tree doesn't show. */
function iteration(t: Tree, draw: Draw): string {
  if (!(t instanceof Node) || t.head !== "in" || t.children.length !== 2) throw new PrintError("a `for` iterates over `in`s");
  const [v, over] = t.children as [Tree, Tree];
  const outer = v instanceof Node && v.head === "outer";
  const name = outer ? "outer " + src((v as Node).children[0] as Tree, draw) : src(v, draw);
  const word = [" in ", " = ", " ∈ "][draw(2)] ?? "";
  return name + word + wrap(over, prec("|>"), draw);
}

const COMPOUND = new Set(["if", "while", "for", "function", "let", "block"]);

/** A statement (a block's child): an expression, or a form that ends with `end`. */
const stmt = (t: Tree, draw: Draw, indent: number) => (t instanceof Node && COMPOUND.has(t.head) ? compound(t, draw, indent) : src(t, draw, indent));

function compound(t: Node, draw: Draw, indent: number): string {
  const pad = "    ".repeat(indent);
  const h = t.head;
  const c = t.children;
  const at = (i: number) => c[i] as Tree;
  if (h === "block") return "begin\n" + blockLines(t, draw, indent + 1) + pad + "end";
  if (h === "while") {
    const cond = condition(at(0), draw);
    return "while " + cond + "\n" + blockLines(at(1), draw, indent + 1) + pad + "end";
  }
  if (h === "for") {
    const it = at(0);
    if (!(it instanceof Node) || it.head !== "iteration" || it.children.length === 0) throw new PrintError("a `for` needs its iterations");
    const specs = join(it.children.map((x) => iteration(x, draw)));
    return "for " + specs + "\n" + blockLines(at(1), draw, indent + 1) + pad + "end";
  }
  if (h === "if") {
    const cond = condition(at(0), draw);
    let out = "if " + cond + "\n" + blockLines(at(1), draw, indent + 1);
    let rest = c.slice(2);
    while (rest.length) {
      const r = rest[0] as Tree;
      if (r instanceof Node && r.head === "elseif") {
        const cnd = condition(r.children[0] as Tree, draw);
        out += pad + "elseif " + cnd + "\n" + blockLines(r.children[1] as Tree, draw, indent + 1);
        rest = r.children.slice(2);
      } else {
        out += pad + "else\n" + blockLines(r, draw, indent + 1);
        rest = [];
      }
    }
    return out + pad + "end";
  }
  if (h === "function") {
    const sig = src(at(0), draw);
    return "function " + sig + "\n" + blockLines(at(1), draw, indent + 1) + pad + "end";
  }
  if (h === "let") {
    const binds = at(0) as Node;
    const bs = join(binds.children.map((b) => src(b, draw)));
    return "let " + bs + "\n" + blockLines(at(1), draw, indent + 1) + pad + "end";
  }
  throw new PrintError(`no compound form for ${h}`);
}

const JOINS = /^[eEfF](?:[-+\p{Nd}]|(?=\n?$))/u;
const BEGIN = /(?<![\p{L}\p{N}_])begin(?![\p{L}\p{N}_])/u;

function src(t: Tree, draw: Draw, indent = 0): string {
  if (t instanceof Leaf) return t.text;
  const h = t.head;
  const c = t.children;
  const at = (i: number) => c[i] as Tree;
  if (h === "toplevel" || h === "toplevel-;") {
    const sep = h === "toplevel-;" ? "; " : "\n";
    return c.map((x) => stmt(x, draw, 0)).join(sep) + (h === "toplevel-;" ? "" : "\n");
  }
  if (COMPOUND.has(h)) return compound(t, draw, indent);
  if (h === "call-i") {
    const a = at(0);
    const op = opText(at(1));
    const p = binPrec(op);
    const right = RIGHT.has(op);
    // A comparison's operand can't be another comparison: `a == b == c` would chain.
    const chains = COMPARISON.has(op);
    if (NARY.has(op)) {
      // The first operand can't be the same chain, or it would join it.
      const same = a instanceof Node && a.head === "call-i" && opText(a.children[1] as Tree) === op;
      const head = same ? "(" + src(a, draw) + ")" : wrap(a, p, draw, false);
      const rest = c.slice(2).map((x) => wrap(x, p, draw, true));
      return joinInfix(rest.map(() => op), [head, ...rest], draw);
    }
    if (c.length !== 3) throw new PrintError(`a binary call with ${c.length - 1} operands`);
    const left = wrap(a, p, draw, right || chains);
    const rightS = wrap(at(2), p, draw, !right || chains);
    return joinInfix([op], [left, rightS], draw);
  }
  if (h === "call-pre") {
    const [op, x] = c as [Tree, Tree];
    let inner = wrap(x, P_UNARY, draw);
    if (x instanceof Node && x.head.startsWith("tuple-p")) {
      // `-(a, b)` and `-()` are calls, and `- (a, b)` an error: no source gives this tree.
      throw new PrintError(`a prefix call on a tuple has no source: ${src(x, never)}`);
    }
    // An operand that starts with an operator could join it (`--x`, and `-%(x)` since 1.14).
    if ((x instanceof Leaf && (x.kind === "Integer" || x.kind === "Float")) || !(isAlpha(first(inner)) || among(first(inner), "_(\"'[:"))) {
      inner = "(" + src(x, draw) + ")";
    } else if (first(inner) === "(" && !oneBracket(inner)) {
      // `!(2,) ^ y` would call `!` on `(2,)`: the whole operand in brackets of its own.
      inner = "(" + inner + ")";
    }
    return opText(op) + inner;
  }
  if (h === "comparison") {
    const parts = c.filter((_, i) => i % 2 === 0).map((x) => wrap(x, P_COMPARE, draw, true));
    return joinInfix(
      c.filter((_, i) => i % 2 === 1).map(opText),
      parts,
      draw,
    );
  }
  if (h === "||" || h === "&&") {
    const p = h === "||" ? P_OR : P_AND;
    const left = wrap(at(0), p, draw, true);
    return left + ` ${h} ` + wrap(at(1), p, draw);
  }
  if (h === "?") {
    const a = condPart(at(0), draw, true);
    const b = condPart(at(1), draw, true);
    return a + " ? " + b + " : " + condPart(at(2), draw, false);
  }
  if (h === "=") {
    // A bare tuple on the right stays bare: in brackets it would be a `tuple-p`.
    const lhs = src(at(0), draw);
    return lhs + " = " + (precOf(at(1)) === 0 ? src(at(1), draw) : wrap(at(1), P_ASSIGN, draw));
  }
  if (h === "op=") {
    const lhs = src(at(0), draw);
    return lhs + ` ${opText(at(1))}= ` + wrap(at(2), P_ASSIGN, draw);
  }
  if (h === "call") {
    const f = at(0);
    const fs = f instanceof Leaf && f.kind === "Identifier" && isAlpha(first(f.text)) ? src(f, draw) : f instanceof Node ? "(" + src(f, draw) + ")" : src(f, draw);
    const args = c.slice(1);
    let params: Node | null = null;
    const tail = args.at(-1);
    if (tail instanceof Node && tail.head === "parameters") {
      params = tail;
      args.pop();
    }
    if (f instanceof Leaf && (f.text === "&" || (PREFIX.has(f.text) && args.length === 1 && !(args[0] instanceof Node && args[0].head === "...")))) {
      throw new PrintError(`\`${f.text}\` before one argument is a prefix call`);
    }
    let s = fs + "(" + join(args.map((a) => arg(a, draw)));
    if (params !== null) s += "; " + join(params.children.map((a) => arg(a, draw)));
    return s + ")";
  }
  if (h === "tuple-p" || h === "tuple-p-,") {
    const inner = join(c.map((x) => arg(x, draw)));
    return "(" + inner + (h === "tuple-p-," || c.length === 1 ? "," : "") + ")";
  }
  if (h === "tuple") return join(c.map((x) => wrap(x, P_ASSIGN + 1, draw)));
  if (h === "juxtapose") {
    const [a, b] = c as [Tree, Tree];
    const left = src(a, draw);
    const right = wrap(b, P_ATOM, draw);
    // Only a name, or what starts with one or a bracket, can follow a number: `35` is one number, and so
    // are `0x…`, `3e-1` and `3f0`.
    const named = isAlpha(first(right)) && !((b instanceof Leaf && b.kind !== "Identifier") || (b instanceof Node && b.head === "block"));
    const joins = (left === "0" && among(first(right), "xXobOB")) || JOINS.test(right);
    return left + (first(right) === "(" || (named && !joins) ? right : "(" + right + ")");
  }
  if (h === "::-i") {
    const left = wrap(at(0), P_DECL, draw, true);
    return left + "::" + wrap(at(1), P_DECL, draw, true);
  }
  if (h === "curly") {
    const head = src(at(0), draw);
    return head + "{" + join(c.slice(1).map((x) => src(x, draw))) + "}";
  }
  if (h === "ref") {
    const base = wrap(at(0), P_ATOM, draw);
    return base + "[" + join(c.slice(1).map((x) => index(x, draw))) + "]";
  }
  if (h === "return" || h === "local" || h === "global") return h + (c.length === 0 ? "" : " " + join(c.map((x) => src(x, draw))));
  if (h === "break" || h === "continue") return h;
  if (h === "function-=") {
    const sig = src(at(0), draw);
    return sig + " = " + wrap(at(1), P_ASSIGN, draw);
  }
  if (h === "...") return wrap(at(0), P_SPLAT + 1, draw) + "...";
  if (h === "&") return "&" + (at(0) instanceof Leaf ? src(at(0), draw) : "(" + src(at(0), draw) + ")");
  if (h === "block-p") {
    // `(a; b)`, and `(a;)` for one statement, since `(a)` is only `a`.
    if (c.length === 0) throw new PrintError("`(;)` is a tuple: a `block-p` needs a statement");
    const inner = join(c.map((x) => stmt(x, draw, indent)), "; ");
    return "(" + inner + (c.length === 1 || draw(7) === 7 ? ";" : "") + ")";
  }
  if (h === "string") return '"' + c.map((x) => (x instanceof Leaf && x.kind === "String" ? [...x.text].slice(1, -1).join("") : "$" + opText(x))).join("") + '"';
  if (h === "char") return opText(at(0));
  if (h === "vect") return "[" + join(c.map((x) => src(x, draw))) + "]";
  throw new PrintError(`no printing for \`${h}\``);
}

/** Whether `s` is one bracketed whole, `(…)`, its first `(` closing at its end. */
function oneBracket(s: string): boolean {
  const chars = [...s];
  let depth = 0;
  let quote: string | null = null;
  for (let i = 0; i < chars.length; i++) {
    const ch = chars[i];
    if (quote !== null) {
      if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") quote = ch;
    else if (ch === "(") depth += 1;
    else if (ch === ")") {
      depth -= 1;
      if (depth === 0) return i === chars.length - 1;
    }
  }
  return false;
}

/** A `?`'s part: a range in it is bracketed, or its `:` would read as the `?`'s own. */
function condPart(t: Tree, draw: Draw, strict: boolean): string {
  const s = wrap(t, P_COND, draw, strict);
  return openColon(s) ? "(" + s + ")" : s;
}

/** Whether `s` has a ` : ` outside brackets, strings and characters. */
function openColon(s: string): boolean {
  const chars = [...s];
  let depth = 0;
  let quote: string | null = null;
  for (let i = 0; i < chars.length; i++) {
    const ch = chars[i] ?? "";
    if (quote !== null) {
      if (ch === "\\") continue;
      if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") quote = ch;
    else if ("([{".includes(ch)) depth += 1;
    else if (")]}".includes(ch)) depth -= 1;
    else if (ch === ":" && depth === 0 && (i > 0 ? chars[i - 1] : "") === " " && chars[i + 1] === " ") return true;
  }
  return false;
}

/** An index. `begin` there is the first index, in brackets too, so no source gives a block in one. */
function index(t: Tree, draw: Draw): string {
  const s = src(t, draw);
  if (BEGIN.test(s)) throw new PrintError(`a block in an index has no source: ${s}`);
  return s;
}

/**
 * An argument in a call or a tuple. `=` there gives a keyword's value, or a parameter's default
 * (`a::Int = 1`), and does so in brackets of its own too: an assignment as an argument is a `block`.
 */
function arg(t: Tree, draw: Draw): string {
  if (t instanceof Node && t.head === "=") {
    const lhs = t.children[0] as Tree;
    if (lhs instanceof Leaf || lhs.head === "::-i") {
      const l = src(lhs, draw);
      const s = l + " = " + wrap(t.children[1] as Tree, P_ASSIGN + 1, draw);
      return draw(7) === 7 ? "(" + s + ")" : s;
    }
  }
  return wrap(t, P_ASSIGN + 1, draw);
}
