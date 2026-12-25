/**
 * syntax's difftest generators and operations (#1983; ported from `tools/python/difftest_gens/syntax.py`):
 * what only syntax's operations reach, then `GENERATORS` and `CRATE`, one entry a line. What other crates
 * use too is in `common.ts`.
 */
import { cratePath } from "../crate_dirs.ts";
import { a, at, bytesInt, type Choices, type Generator, genCharLiteral, genCharText, genEscapeText } from "./common.ts";
import type { Crate } from "./index.ts";

const ASCII_PIECES = ['"', "$", "\\", "\x00", "0", "7", "a", "F", "g", " ", "\t", "\n", "\x1b", "\x7f", "\x01"].map(a);
const UNICODE_PIECES = ["\u00e9", "\u0085", "\u200b", "\u{e0001}", "\u2200", "\u{1f600}", "\u00a0"].map(a);

/**
 * An ErrorInvalidUTF8 token's text: one invalid character, or, as a string's text can be, several
 * characters with at least one invalid among them, and the ones `escape_string` treats apart (quotes, `$`,
 * `\`, control characters, NUL before an octal digit, a hex digit after an unprintable character,
 * printable and unprintable Unicode).
 */
export function genInvalidText(c: Choices): bigint {
  let out = genOneInvalid(c);
  for (let i = c.draw(1) !== 0n ? c.draw(5) : 0n; i > 0n; i--) {
    const k = c.draw(2);
    const piece = k === 0n ? genOneInvalid(c) : k === 1n ? at(ASCII_PIECES, c.draw(14)) : at(UNICODE_PIECES, c.draw(6));
    // Before or after; never a NUL first, which the number that carries the text would lose.
    out = c.draw(1) !== 0n && piece[0] !== 0 ? [...piece, ...out] : [...out, ...piece];
  }
  return bytesInt(out);
}

/**
 * One invalid character's bytes: a continuation byte without a lead, `F8` to `FF`, a lead cut short, an
 * overlong form, a surrogate, or a code point past U+10FFFF, continuation bytes at random.
 */
export function genOneInvalid(c: Choices): number[] {
  const cont = (lo = 0x80, hi = 0xbf): number => lo + Number(c.draw(hi - lo));
  const k = c.draw(6);
  if (k === 0n) return [cont()];
  if (k === 1n) return [0xf8 + Number(c.draw(7))];
  if (k === 2n) {
    // Python builds each list, its entries draws, before it draws the index.
    const leads = [0xc2 + Number(c.draw(0xdf - 0xc2)), 0xe1 + Number(c.draw(0xec - 0xe1)), 0xf1 + Number(c.draw(2))];
    const lead = at(leads, c.draw(2));
    const need = lead < 0xe0 ? 1 : lead < 0xf0 ? 2 : 3;
    const out = [lead];
    for (let i = c.draw(need - 1); i > 0n; i--) out.push(cont());
    return out;
  }
  if (k === 3n) {
    const forms = [[0xc0, cont()], [0xc1, cont()], [0xe0, cont(0x80, 0x9f), cont()], [0xf0, cont(0x80, 0x8f), cont(), cont()]];
    return at(forms, c.draw(3));
  }
  if (k === 4n) return [0xed, cont(0xa0, 0xbf), cont()];
  const lead = at([0xf4, 0xf5, 0xf6, 0xf7], c.draw(3));
  return [lead, lead === 0xf4 ? cont(0x90, 0xbf) : cont(), cont(), cont()];
}

const INT_FORMS: [number[], number[]][] = [
  [a(""), a("0123456789")],
  [a("0x"), a("0123456789abcdefABCDEF")],
  [a("0b"), a("01")],
  [a("0o"), a("01234567")],
];

/** An integer literal: decimal, or `0x`, `0b` or `0o` and digits, with `_` between some and leading zeros, short or past 128 bits. */
export function genIntLiteral(c: Choices): bigint {
  const [prefix, digits] = at(INT_FORMS, c.draw(3));
  const out = [...prefix];
  const n = 1n + (c.draw(1) !== 0n ? c.draw(5) : c.draw(45));
  for (let i = 0n; i < n; i++) {
    if (i !== 0n && c.draw(7) === 0n) out.push(0x5f);
    out.push(at(digits, c.draw(digits.length - 1)));
  }
  if (out[0] === 48 && prefix.length === 0 && out.length > 1 && c.draw(1) !== 0n) out[0] = 49;
  return bytesInt(out);
}

const ANY_PIECES = [
  "(", ")", "[", "]", "{", "}", ",", ";", "\n", " ", "x", "1", "2.5", "begin", "end", "if",
  "elseif", "else", "function", "f(x)", "=", "+", "-", "*", "->", ".", "..", "...", "'", '"s"',
  '"""\n  a\n  b\n  """', '"""\n\ta $x\n\t"""', "```\n  c\n ```", "@m", "::", "<:", "where", "for i in 1:2",
  "let", "try", "catch", "do", "import A.B", "using", "export", "#c", "#= c =#", "$", ":", "?", "&&", "||",
  "'a'", "return", "struct S", "module M", "quote", "\\", "x...", ".+", "[1 2; 3 4]", "(;)", "a.b", "`cmd`",
].map(a);

/**
 * Julia-shaped text for the tree's shape: brackets, blocks and keywords (balanced or not), operators, calls,
 * macros, comments, strings and characters, interpolation, and indented triple-quoted strings, whose
 * indentation the parser steals from their chunks.
 */
export function genAnyText(c: Choices): bigint {
  const out: number[] = [];
  for (let i = 1n + c.draw(15); i > 0n; i--) {
    out.push(...at(ANY_PIECES, c.draw(ANY_PIECES.length - 1)));
    if (c.draw(2) === 0n) out.push(0x20);
  }
  return bytesInt(out);
}

export const GENERATORS: Record<string, Generator> = {
  esctext: genEscapeText,
  charlit: genCharLiteral,
  chartext: genCharText,
  invalidtext: genInvalidText,
  intlit: genIntLiteral,
  anytext: genAnyText,
};

export const CRATE: Crate = {
  driver: `//${cratePath("syntax")}/driver:syntax_driver_unproved`,
  binary: `bazel-bin/${cratePath("syntax")}/driver/syntax_driver_unproved`,
  ops: {
    float: ["floatlit"],
    unescape: ["esctext"],
    strlit: ["esctext"],
    rawstr: ["esctext"],
    rawcmd: ["esctext"],
    charlit: ["charlit"],
    reprchar: ["chartext"],
    reprinvalid: ["invalidtext"],
    validate: ["source"],
    int: ["intlit"],
    scaled: ["floatlit"],
    wellformed: ["anytext"],
    aligned: ["anytext"],
  },
};
