/**
 * Julia's name for each of Verne's token kinds and tree heads, as JuliaSyntax prints them (#829: ported from
 * `tests/conformance/lexer/julia_names.py`, which stays for its Python importers:
 * `spec_parse.py` and the syntax matchers' `names.py`). `julia_names.test.ts` checks that the two
 * copies' tables are the same, so change both.
 */

const BASE_NAMES: Record<string, string> = {
  BoolLiteral: "Bool", At: "@", Comma: ",", Semicolon: ";", LBracket: "[", RBracket: "]",
  LBrace: "{", RBrace: "}", LParen: "(", RParen: ")", Question: "?", Dollar: "$", Tilde: "~",
  Eq: "=", EqEq: "==", EqEqEq: "===", PairArrow: "=>", Not: "!", NotEq: "!=", NotEqEq: "!==",
  Greater: ">", GreaterEq: ">=", Supertype: ">:", RShift: ">>", URShift: ">>>", Less: "<",
  LessEq: "<=", Subtype: "<:", LPipe: "<|", LShift: "<<", LongLeftArrow: "<--",
  LongLeftRightArrow: "<-->", Colon: ":", ColonColon: "::", ColonEq: ":=", Bar: "|", RPipe: "|>",
  BarBar: "||", Amp: "&", AmpAmp: "&&", Percent: "%", Slash: "/", SlashSlash: "//",
  Backslash: "\\", Dot: ".", Plus: "+", PlusPlus: "++", PlusPercent: "+%",
  MinusPercent: "-%", StarPercent: "*%", CharQuote: "'",
  Minus: "-", Arrow: "->", LongArrow: "-->", Star: "*", Caret: "^", CompoundOp: "Operator",
  ErrorStarStar: "Error**", Quote: '"', TripleQuote: '"""', Backtick: "`", TripleBacktick: "```",
  Prime: "'",
};

/**
 * Julia 1.14 (#366): most operators are one kind, `Operator`, told apart by a precedence that the token
 * carries; a few keep their own kind and carry one too. Verne's kinds keep their names and project to
 * these. A suffixed operator is an `Operator` with its base precedence (the projection's business, as
 * it needs the text).
 */
export const OPERATOR: Record<string, string> = {
  EqEq: "COMPARISON", EqEqEq: "COMPARISON", NotEq: "COMPARISON", NotEqEq: "COMPARISON",
  GreaterEq: "COMPARISON", LessEq: "COMPARISON", PairArrow: "PAIRARROW", RShift: "BITSHIFT",
  URShift: "BITSHIFT", LShift: "BITSHIFT", LPipe: "PIPE_LT", RPipe: "PIPE_GT",
  LongLeftArrow: "ARROW", LongLeftRightArrow: "ARROW", Bar: "PLUS", Percent: "TIMES",
  Slash: "TIMES", Backslash: "TIMES", SlashSlash: "RATIONAL", Caret: "POWER",
  CompoundOp: "COMPOUND_ASSIGN",
};

export const OWN_PRECEDENCE: Record<string, string> = {
  Dollar: "PLUS", Greater: "COMPARISON", Less: "COMPARISON", Colon: "COLON", Amp: "TIMES",
  Plus: "PLUS", PlusPlus: "PLUS", Minus: "PLUS", Arrow: "ARROW", LongArrow: "ARROW",
  Star: "TIMES", Prime: "QUOTE", PlusPercent: "PLUS", MinusPercent: "PLUS", StarPercent: "TIMES",
};

/** Each kind's text, where it has one: its 1.13 name. */
export const TEXT: Record<string, string> = { ...BASE_NAMES };

/** Each kind's name in Julia 1.14: its text, but `Operator` for the kinds that became one. */
export const NAMES: Record<string, string> = { ...BASE_NAMES, ...Object.fromEntries(Object.keys(OPERATOR).map((k) => [k, "Operator"])) };

const own = (table: Record<string, string>, key: string) => (Object.hasOwn(table, key) ? table[key] : undefined);

export function juliaName(kind: string): string {
  if (kind.startsWith("Kw")) return kind.slice(2).toLowerCase();
  return own(NAMES, kind) ?? kind;
}

/** The precedence that Julia 1.14's token of this kind carries, as `PREC_...`, or ''. */
export function juliaPrecedence(kind: string): string {
  const p = own(OPERATOR, kind) || own(OWN_PRECEDENCE, kind);
  return p ? `PREC_${p}` : "";
}

/** The text of a kind's token, where it has one (an operator's or a delimiter's), or its name. */
export function juliaText(kind: string): string {
  if (kind.startsWith("Kw")) return kind.slice(2).toLowerCase();
  return own(TEXT, kind) ?? kind;
}

/**
 * The eleven operators outside ASCII that keep a kind of their own in Julia 1.14; the others are
 * `Operator`s (crates/verne/syntax/matchers/src/julia.rt has the same rule).
 */
export const OWN_POINTS = new Set([0x2208, 0x22c6, 0x00b1, 0x2213, 0x00ac, 0x221a, 0x221b, 0x221c, 0x2254, 0x2a74, 0x2255]);

/** Python's `str.isalnum` on one character: a letter or a number. */
export const isAlnumChar = (ch: string) => /^[\p{L}\p{N}]$/u.test(ch);

const utf8 = (s: string) => new TextEncoder().encode(s);
const sameBytes = (a: Uint8Array, b: Uint8Array) => a.length === b.length && a.every((x, i) => x === b[i]);

/**
 * A token's name in Julia 1.14, from its Verne kind (and code point) and its text (bytes): an operator
 * outside ASCII without a kind of its own, a compound assignment's operator (but `+%`, `-%` and `*%`),
 * and any operator with a suffix are `Operator`s.
 */
export function juliaTokenName(kind: string, point: number, text: Uint8Array): string {
  if (kind === "UnicodeOperator") {
    const ch = String.fromCodePoint(point);
    return OWN_POINTS.has(point) && sameBytes(text, utf8(ch)) ? ch : "Operator";
  }
  if (kind === "CompoundOp") {
    const t = new TextDecoder().decode(text);
    return ["+%", "-%", "*%"].includes(t) && sameBytes(text, utf8(t)) ? t : "Operator";
  }
  const base = juliaText(kind);
  const b = utf8(base);
  const first = [...base][0];
  if (first !== undefined && !isAlnumChar(first) && text.length > b.length && sameBytes(text.subarray(0, b.length), b)) return "Operator";
  return juliaName(kind);
}

/**
 * Julia's name for each tree head (`Head` in crates/verne/syntax/src/tree.rt) whose name isn't its
 * Verne name in lower case, as JuliaSyntax's `untokenize` prints it.
 */
export const HEAD_NAMES: Record<string, string> = {
  StringLit: "string",
  Cmdstring: "cmdstring",
  CharLit: "char",
  MacroName: "macro_name",
  TypedHcat: "typed_hcat",
  TypedVcat: "typed_vcat",
  TypedNcat: "typed_ncat",
  TypedComprehension: "typed_comprehension",
  DotEq: ".=",
  DotOpEq: ".op=",
  DotAndAnd: ".&&",
  DotOrOr: ".||",
  DotPrime: ".'",
  StrMacroName: "StrMacroName",
  CmdMacroName: "CmdMacroName",
  Placeholder: "Placeholder",
  Error: "error",
  ErrorInvalidEscapeSequence: "ErrorInvalidEscapeSequence",
  ErrorNumericOverflow: "ErrorNumericOverflow",
  ErrorOverLongCharacter: "ErrorOverLongCharacter",
  Tombstone: "TOMBSTONE",
  OpEq: "op=",
  DotsIdentifier: "DotsIdentifier",
  Splat: "...",
};

/** A tree head's name in Julia, from its Verne name. */
export const juliaHeadName = (head: string) => (Object.hasOwn(HEAD_NAMES, head) ? (HEAD_NAMES[head] as string) : head.toLowerCase());
