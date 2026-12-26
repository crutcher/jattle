/**
 * What more than one crate's difftest generators use, in TypeScript (#1971; the port of
 * `tools/python/difftest_gens/common.py`, a piece at a time): the stream of choices, and the operand
 * generators the ported crates reach.
 *
 * **The rule of the port.** Each function here is its Python namesake's draw for draw: the same calls
 * of `draw`, in the same order, with the same bounds, so a stream makes the same value on both sides
 * and a seed the same cases. While another crate's Python generators still use a function, both copies
 * stay, and `difftest_gens.test.ts` holds them equal through the case server's `gen` request.
 *
 * Values are bigints: a choice can be up to 2^64 - 1, and an operand any size.
 */
import { atom, COMPARISON, type Filler, Node, PREFIX, source, template, type Tree } from "../jtree.ts";
import { PyRandom } from "../pyrandom.ts";

/** The stream of choices of one case: drawn at random, or replayed from a stream given (`difftest.py`'s `Choices`). */
export class Choices {
  /** The most choices a case takes; past it every draw is 0. The same as `crates/rattle/check`'s. */
  static readonly LIMIT = 8192;
  readonly made: bigint[] = [];
  /**
   * A case's focus, which one generator sets and the later ones of the same case read (eval's division
   * focus, #2166; Python keeps it as attributes on the choices): whether it is on, and the tags drawn.
   */
  focus = false;
  tags: bigint[] | null = null;

  constructor(
    readonly given: bigint[] | null = null,
    readonly rng: PyRandom | null = null,
  ) {}

  /** A number from 0 to `top`. A replayed draw takes the next choice, cut to `top`, and past the end 0. */
  draw(top: number | bigint): bigint {
    const t = BigInt(top);
    const i = this.made.length;
    let value: bigint;
    if (i >= Choices.LIMIT) value = 0n;
    else if (this.given !== null) {
      const g = this.given[i];
      value = g === undefined ? 0n : g < t ? g : t;
    } else value = (this.rng as PyRandom).randintBig(0n, t);
    this.made.push(value);
    return value;
  }
}

/** `list[i]` as Python indexes: a negative `i` counts from the end (a replayed stream may hold one). */
export const at = <T>(list: ArrayLike<T>, i: bigint): T => list[Number(i < 0n ? BigInt(list.length) + i : i)] as T;

/** A generator: an operand from choices. */
export type Generator = (c: Choices) => bigint;

/** A generator of several operands drawn together, where one depends on another (`x^n`'s, #793). */
export type OperandsGenerator = (c: Choices) => bigint[];

/**
 * A program's bytes as an operand (Python's `Program(bytes)`, #1657), written two hex digits to a byte
 * (`line`), so that a leading zero byte stays: the `types` driver and oracle read it with `hex_bytes`,
 * where a number's hex would drop it. Each byte must be 0 to 255, or it throws, as Python's `bytes` raises.
 */
export class Program {
  readonly bytes: readonly number[];
  constructor(bytes: readonly number[]) {
    for (const b of bytes) if (!Number.isInteger(b) || b < 0 || b > 255) throw new Error(`ValueError: bytes must be in range(0, 256), not ${b}`);
    this.bytes = bytes;
  }

  /** Two hex digits a byte: Python's `bytes.hex()`. */
  hex(): string {
    return this.bytes.map((b) => b.toString(16).padStart(2, "0")).join("");
  }
}

/** A generator of a program (`types`'s). */
export type ProgramGenerator = (c: Choices) => Program;

/** An operand: a number, written in hex, or a program, written byte by byte. */
export type Operand = bigint | Program;

export const W = 1n << 64n;

/** Whether a sequence goes on. A 0 ends it, so a sequence shrinks by deleting elements. */
export const more = (c: Choices, average: number) => c.draw(average) !== 0n;

/** Edge values of a word, the simplest first. The same as crates/rattle/check's. */
export const EDGES = [0n, 1n, 2n, W - 1n, 1n << 63n, (1n << 63n) - 1n, 1n << 32n, (1n << 32n) - 1n, W - 2n, 10n];

/** Any word, an edge value about half the time. */
export function edgyWord(c: Choices): bigint {
  const pick = c.draw(19);
  if (pick < BigInt(EDGES.length)) return at(EDGES, pick);
  return c.draw(W - 1n);
}

/** One of `choices`, drawn; the first is the simplest. */
export const pick = <T>(c: Choices, choices: readonly T[]): T => at(choices, c.draw(choices.length - 1));

// ---- Julia's operators, one table for every program generator (#605, #749)

export const ARITH = ["+", "-", "*"];
export const DIVIDE = ["÷", "%"];
export const COMPARE = ["==", "!=", "<", "<=", ">", ">="];
export const BITS = ["&", "|"];
export const SHIFTS = ["<<", ">>", ">>>"];
export const LOGIC = ["&&", "||"];
/** What each generator's layer takes: M4's syntax, its evaluator (which has `/` with floats), M5's statements when they run (`===` for tuples). */
export const OPERATORS: Record<string, string[]> = {
  m4expr: [...ARITH, "/", "%", "^", ...COMPARE, ...LOGIC, "÷"],
  m4prog: [...ARITH, ...DIVIDE, ...COMPARE, ...BITS, "⊻", ...SHIFTS, "===", "!==", ...LOGIC, "≤", "≠", "^"],
  m5run: [...ARITH, ...DIVIDE, ...COMPARE, ...BITS, ...LOGIC, "===", "^"],
};
/** The operators of compound assignment (`x += 1`). */
export const ASSIGN_OPS: Record<string, string[]> = {
  m5prog: [...ARITH, "/", "%", "^", ...BITS, "÷"],
  m5run: [...ARITH, ...DIVIDE, ...BITS, "^"],
};

// ---- Operands

/** A natural of a few limbs, or now and then of many, each limb an edge value about half the time. */
export function genNat(c: Choices): bigint {
  // The mix of crates/math/nat/testing's nats(): LONG_ONE_IN 8, LONG_AVERAGE_LIMBS 20, AVERAGE_LIMBS 3, MAX_LIMBS 64.
  const average = c.draw(7) === 7n ? 20 : 3;
  let n = 0n;
  let k = 0n;
  while (k < 64n && more(c, average)) {
    n += edgyWord(c) << (64n * k);
    k++;
  }
  return n;
}

export const genWord: Generator = edgyWord;

/** A signed integer: a sign, then a natural biased to limb edges. */
export function genInt(c: Choices): bigint {
  const negative = c.draw(1) === 1n;
  const n = genNat(c);
  return negative ? -n : n;
}

/** A shift or a bit index: small, or near the edge of a limb. */
export function genShift(c: Choices): bigint {
  if (c.draw(1) === 0n) return c.draw(400);
  const v = 64n * c.draw(5) + c.draw(2) - 1n;
  return v > 0n ? v : 0n;
}

/** A small exponent, so that powers stay a few hundred limbs. */
export const genExponent: Generator = (c) => c.draw(20);

/** Julia's digits, and characters that aren't digits in any base (no space, sign or `_`, which Julia's `parse` reads and `Nat::from_text` doesn't). */
export const TEXT_CHARS = Buffer.from("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz");
export const NOT_DIGITS = Buffer.from("!/:@[`{~");

/** Bytes as one number, big-endian: Python's `int.from_bytes(b, "big")`. */
export const bytesInt = (bytes: Iterable<number>) => [...bytes].reduce((n, b) => (n << 8n) | BigInt(b), 0n);

/** A natural's bytes, big-endian and as few as hold it (none for 0): Python's `n.to_bytes((n.bit_length() + 7) // 8, "big")`. */
export function intBytes(n: bigint): number[] {
  if (n === 0n) return [];
  const h = n.toString(16);
  return [...Buffer.from(h.length % 2 ? `0${h}` : h, "hex")];
}

/** Text of up to 8 characters, mostly digits, as a number whose bytes are the text. */
export function genText(c: Choices): bigint {
  const out: number[] = [];
  for (let i = c.draw(8); i > 0n; i--) {
    if (c.draw(9) === 0n) out.push(at(NOT_DIGITS, c.draw(NOT_DIGITS.length - 1)));
    else out.push(at(TEXT_CHARS, c.draw(TEXT_CHARS.length - 1)));
  }
  return bytesInt(out);
}

/** A base for digits: a common one, or any from 2 to 62. */
export function genBase(c: Choices): bigint {
  if (c.draw(1) === 0n) return at([2n, 10n, 16n, 8n, 36n, 62n], c.draw(5));
  return 2n + c.draw(60);
}

/** A precision in bits: a common one, or any from 1 to 300. */
export function genPrecision(c: Choices): bigint {
  if (c.draw(1) === 0n) return at([1n, 2n, 24n, 53n, 64n, 113n, 128n, 63n, 65n], c.draw(8));
  return 1n + c.draw(299);
}

/**
 * A Float64's bit pattern, by its fields: a sign, an exponent field at its edges (subnormals and zero,
 * the smallest normals, around 1, where integers stop being exact, the largest, and the infinities and
 * NaNs) or anywhere, and digits that are edgy or anywhere.
 */
export function genF64(c: Choices): bigint {
  const sign = c.draw(1);
  const field = c.draw(1) === 0n ? at([0n, 1n, 2n, 1022n, 1023n, 1024n, 1075n, 1076n, 2045n, 2046n, 2047n], c.draw(10)) : c.draw(2047);
  const digits = c.draw(1) === 0n ? pyMod(edgyWord(c), 1n << 52n) : at([0n, 1n, (1n << 52n) - 1n, 1n << 51n], c.draw(3));
  return (sign << 63n) | (field << 52n) | digits;
}

/** Python's `a % b`: the sign of `b` (a replayed stream can make `a` negative). */
export const pyMod = (a: bigint, b: bigint) => ((a % b) + b) % b;

/** A Float64's bit pattern: Python's `struct.unpack("<Q", struct.pack("<d", x))[0]`. */
export function f64Bits(x: number): bigint {
  const view = new DataView(new ArrayBuffer(8));
  view.setFloat64(0, x);
  return view.getBigUint64(0);
}

/**
 * Python's `10.0 ** e`, for the exponents the generators reach (up to 5, and any below). JavaScript's
 * `**` isn't promised correctly rounded; a decimal literal is, and it equals Python's for every `e`
 * from -340 to 22 (Python's differs at 23).
 */
export const tenTo = (e: bigint) => Number(`1e${e}`);

/**
 * A float's bits for printing: any pattern, or a value where Julia's layout changes (10^-6 to 10^8, so
 * plain and exponent forms both), short decimals among them, and whole numbers.
 */
export function genF64Print(c: Choices): bigint {
  const k = c.draw(3);
  if (k === 0n) return genF64Bits(c);
  let x: number;
  if (k === 1n) {
    const m = Number(c.draw(10n ** 6n));
    x = m * tenTo(c.draw(14) - 9n);
  } else if (k === 2n) {
    const m = Number(c.draw(1n << 53n));
    x = m / Number(1n << c.draw(60));
  } else x = Number(c.draw(10n ** 7n));
  if (c.draw(1) !== 0n) x = -x;
  return f64Bits(x);
}

/** A Float64's edge bit patterns: zeros, infinities, NaNs with payloads, subnormals, the extremes, ±1, 2 and 0.5. */
export const F64_EDGES = [
  0n, 1n << 63n, 0x7ff0000000000000n, 0xfff0000000000000n, 0x7ff8000000000000n, 0xfff8000000000000n,
  0x7ff8000000000001n, 0xfff8000000000002n, 0x7ff0000000000001n, 0xfff0000000000003n, 0x7ff7ffffffffffffn,
  0x0000000000000001n, 0x8000000000000001n, 0x000fffffffffffffn, 0x0010000000000000n, 0x7fefffffffffffffn,
  0xffefffffffffffffn, 0x3ff0000000000000n, 0xbff0000000000000n, 0x4000000000000000n, 0x3fe0000000000000n,
];

/**
 * A Float64's bits: zeros, infinities, quiet and signalling NaNs with payloads and either sign,
 * subnormals, the extremes, ±1, or any bits.
 */
export function genF64Bits(c: Choices): bigint {
  if (c.draw(1) !== 0n) return at(F64_EDGES, c.draw(F64_EDGES.length - 1));
  return c.draw(W - 1n);
}

/** A Float64's bits: genF64's fields (the exponent's edges, subnormals, NaN payloads) or genF64Bits' edges and any bits. */
export const genF64Any = (c: Choices): bigint => (c.draw(1) !== 0n ? genF64(c) : genF64Bits(c));

/**
 * An Int64 word where floats stop being exact or Int64 ends: small, 2^53 and its neighbours, ±2^62,
 * ±2^63 and their neighbours; otherwise any edgy word.
 */
export function genIntNear(c: Choices): bigint {
  const k = c.draw(2);
  let v: bigint;
  if (k === 0n) v = c.draw(2000) - 1000n;
  else if (k === 1n) {
    const p53 = 1n << 53n;
    const p62 = 1n << 62n;
    const p63 = 1n << 63n;
    v = at([p53, p53 + 1n, p53 - 1n, -p53 - 1n, p62, -p62, p63 - 1n, -p63, -p63 + 1n], c.draw(8));
  } else return edgyWord(c);
  return pyMod(v, W);
}

/** A string's UTF-8 bytes (`"…".encode()`; ASCII text as `b"…"`). */
export const a = (s: string): number[] => [...Buffer.from(s, "utf8")];

/** A natural's text: Python's `n.to_bytes((n.bit_length() + 7) // 8, "big")`. */
const text = intBytes;

/** `range(n)` for a drawn `n`: none when it is 0 or less (a replayed choice can be negative). */
function times(n: bigint, f: (i: bigint) => void): void {
  for (let i = 0n; i < n; i++) f(i);
}

/**
 * A float literal as Julia writes one, biased to the edges of Float64's and Float32's ranges: decimal
 * (exponent letter e or E, or f for a Float32) or hexadecimal (p), with `_` between some digits, a point,
 * and an exponent near where values overflow or round to zero. Some mantissas are the edges themselves
 * (the largest Float64, half the least subnormal, ...), at their full length.
 */
export function genFloatLiteral(c: Choices): bigint {
  const digits = (alphabet: number[], n: bigint): number[] => {
    const out: number[] = [];
    times(n, (i) => {
      if (i !== 0n && c.draw(9) === 0n) out.push(0x5f);
      out.push(at(alphabet, c.draw(alphabet.length - 1)));
    });
    return out;
  };
  const startsZeroPoint = (b: number[]) => b[0] === 0x30 && b[1] === 0x2e;
  const mantissa = (alphabet: number[], edges: number[][]): number[] => {
    if (c.draw(2) === 0n) return at(edges, c.draw(edges.length - 1));
    let out: number[] = [];
    if (c.draw(4) === 0n) {
      out = a("0.");
      times(c.draw(30), () => out.push(0x30));
    }
    out.push(...digits(alphabet, 1n + c.draw(19)));
    if (!startsZeroPoint(out) && c.draw(1) !== 0n) out.push(0x2e, ...digits(alphabet, c.draw(12)));
    return out;
  };
  const exponent = (edges: bigint[], top: number): number[] => {
    const sign = at([a(""), a("-"), a("+")], c.draw(2));
    const n = c.draw(3) !== 0n ? at(edges, c.draw(edges.length - 1)) + c.draw(4) - 2n : c.draw(top);
    return [...sign, ...a(String(n > 0n ? n : 0n))];
  };
  if (c.draw(2) === 0n) {
    const edges = ["1", "1.8", "1.fffffffffffff8", "1.fffffffffffff", "1.fffffffffffff7", "1.0000000000001", "1.fffffe", "1.ffffff", "1.fffffefffffff", "0.8", "2"].map(a);
    const m = mantissa(a("0123456789abcdef"), edges);
    const e = exponent([0n, 126n, 128n, 149n, 150n, 151n, 1022n, 1024n, 1074n, 1075n, 1076n, 1077n], 3000);
    return bytesInt([...a("0x"), ...m, ...a("p"), ...e]);
  }
  const edges = [
    "1.7976931348623157",
    "1.7976931348623158",
    "1.797693134862315807937",
    "1.7976931348623159",
    "2.4703282292062327",
    "2.4703282292062328",
    "2.470328229206232720882",
    "4.9406564584124654",
    "3.4028235",
    "3.40282357",
    "1.4012984643",
    "7.006492321624085",
    "7.0064923216240862",
    "1",
  ].map(a);
  const out = mantissa(a("0123456789"), edges);
  if (c.draw(4) !== 0n) {
    const letter = at([a("e"), a("E"), a("f")], c.draw(2));
    out.push(...letter, ...exponent([38n, 39n, 45n, 46n, 50n, 307n, 308n, 309n, 310n, 323n, 324n, 325n, 330n, 400n], 1000));
  }
  return bytesInt(out);
}

const ESCAPE_PIECES = [
  a("a"), a("Z"), a(" "), a("\r\n"), a("\r"), a("\n"), a("\u00e9"), a("\u2200"), a("\\"), a("\\n"), a("\\t"),
  a("\\e"), a("\\q"), a("\\$"), a('\\"'), a("\\x"), a("\\u"), a("\\U"), a("\\0"), a("\\3"), a("\\7"), a("\\8"), a("{"),
];
const HEXES = a("0123456789abcdefABCDEFg");

/**
 * The inside of a string literal, biased to escapes: plain bytes, `\r\n` and `\r`, one-letter escapes
 * good and bad, `\x`, `\u` and `\U` with too few, enough or too many hex digits (some out of Unicode's
 * range), octal escapes up to and past 255, multi-byte UTF-8, and a `\` at the end.
 */
export function genEscapeText(c: Choices): bigint {
  const out: number[] = [];
  times(c.draw(8), () => {
    out.push(...at(ESCAPE_PIECES, c.draw(ESCAPE_PIECES.length - 1)));
    times(c.draw(1) !== 0n ? c.draw(9) : 0n, () => out.push(at(HEXES, c.draw(HEXES.length - 1))));
  });
  return bytesInt(out);
}

const CHAR_POINTS = [
  7, 8, 9, 10, 11, 12, 13, 27, 31, 32, 39, 65, 92, 126, 127, 0x80, 0x85, 0xa0, 0xad, 0xe9, 0x378, 0x200b, 0x2028, 0x2200, 0xe000, 0xfeff, 0xfffd,
  0xffff, 0x10000, 0x1f600, 0xe0001, 0x10ffff,
].map(BigInt);
const BAD_UTF8 = [
  [0xc0, 0x80], [0xc1, 0xbf], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80], [0xf4, 0x90, 0x80, 0x80], [0xf8, 0x88, 0x80, 0x80, 0x80],
  [0x80], [0xbf], [0xc3], [0xe2, 0x88], [0xf0, 0x9f, 0x98], [0xff],
];
const CHAR_TAILS = [a("a"), [0x80], [0xc3], a("'")];

/**
 * A character's bytes, as an error token starts with one, then maybe a byte more: control characters and
 * the ones `repr` names (`\e`, `'`, `\`; not NUL, which a text can't start with here), printable ASCII,
 * code points across Unicode (unassigned, private use, format characters, the last one), and bad UTF-8:
 * overlong forms, surrogates, past U+10FFFF, a lone continuation, and a lead cut short.
 */
export function genCharText(c: Choices): bigint {
  const k = c.draw(3);
  let out: number[];
  if (k === 0n) out = at(BAD_UTF8, c.draw(BAD_UTF8.length - 1));
  else {
    let p = k === 1n ? at(CHAR_POINTS, c.draw(CHAR_POINTS.length - 1)) : c.draw(0x10ffff);
    if ((0xd800n <= p && p <= 0xdfffn) || p === 0n) p = 0xfffdn;
    out = a(String.fromCodePoint(Number(p)));
  }
  if (c.draw(2) === 0n) out = [...out, ...at(CHAR_TAILS, c.draw(3))];
  return bytesInt(out);
}

const hex2 = (b: number | bigint) => b.toString(16).padStart(2, "0");
/** `\x` escapes for each byte. */
const hexEscapes = (bs: readonly (number | bigint)[]): number[] => a(bs.map((b) => `\\x${hex2(b)}`).join(""));
const X_FORMS = [
  a("A"), [0xc3, 0xa9], [0xe2, 0x88, 0x80], [0xf0, 0x9f, 0x98, 0x80], [0xc0, 0x80], [0xe0, 0x80], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80],
  [0xf4, 0x90, 0x80, 0x80], [0xf8, 0x88], [0xff], [0x80], [0x80, 0x80], [0xc3], [0xf0, 0x9f, 0x98],
];
const CHAR_POINTS_U = [0n, 0x41n, 0x7fn, 0x80n, 0xe9n, 0x7ffn, 0x800n, 0xd7ffn, 0xd800n, 0xdfffn, 0xe000n, 0xffffn, 0x10000n, 0x10ffffn, 0x110000n, 0xffffffffn];
const CHAR_ESCAPES = [
  a("\\n"), a("\\t"), a("\\0"), a("\\7"), a("\\377"), a("\\400"), a("\\'"), a("\\\\"), a("\\q"), a("\\"), a("\\x"),
  a("\\xg"), a("\\u"), a("\\U110000"), a("a"), a("\u00e9"),
];
const CHAR_MORE = [a("a"), a("\\n"), a("\\x80"), [0x80], a("\\")];

/**
 * The text between a character literal's quotes (#70): a character's bytes (`genCharText`), or escapes that
 * make one: `\x` bytes that form a character, an overlong or cut-short one, or more than one; `\u` and
 * `\U` across Unicode, surrogates and past U+10FFFF; octal; one-letter escapes good and bad; and sometimes
 * a byte or an escape more, which makes it more than one.
 */
export function genCharLiteral(c: Choices): bigint {
  const k = c.draw(5);
  let out: number[];
  if (k === 0n) out = intBytes(genCharText(c));
  // As `\x` escapes: whole characters, overlong, surrogate, past U+10FFFF, cut short, lone.
  else if (k === 1n) out = hexEscapes(at(X_FORMS, c.draw(X_FORMS.length - 1)));
  else if (k === 2n) {
    const bs: bigint[] = [];
    for (let i = 1n + c.draw(4); i > 0n; i--) bs.push(c.draw(255));
    out = hexEscapes(bs);
  } else if (k === 3n) {
    // Python builds the list, its last entry a draw, before it draws the index.
    const p = at([...CHAR_POINTS_U, c.draw(0x10ffff)], c.draw(16));
    const digits = a(p.toString(16));
    if (p <= 0xffffn && c.draw(1) !== 0n) out = [...a("\\u"), ...digits.slice(0, 4)];
    else out = [...a("\\U"), ...digits.slice(0, 8)];
  } else out = at(CHAR_ESCAPES, c.draw(15));
  if (c.draw(3) === 0n) out = [...out, ...at(CHAR_MORE, c.draw(4))];
  return bytesInt(out);
}

const CHAR_BODIES = [a("a"), a("\\n"), a("\\x41"), a("\\u2200"), a("\\q"), a("ab"), a("\\777"), a("\u00e9"), a("\\U110000"), a("")];
const SIGNS = [a(""), a(""), a("-"), a("+"), a("\u2212")];
const ERROR_TOKENS = [a("\u200b"), a("\u00a0"), [0xff], [0xed, 0xa0, 0x80], [0xf5, 0x80, 0x80, 0x80], a("\u2603"), [0x80]];
const ODD_FORMS = [a("x**y"), a("1.+2"), a("0x1.8"), a("2.x"), a("#= open"), a("x = 1"), a("f(x, 2)"), a("[1, 2]"), a('"a\u202a"'), a('"\u202c\u202a"'), a("#= \u2067 =#")];
const PLAIN = [a("x"), a("y"), a("f("), a(")"), a("+"), a("="), a("1"), a("begin"), a("end")];
const SEPARATORS = [a(" "), a("\n"), a("; "), a(", ")];

/**
 * A few lines of Julia dense with what validate_tokens checks: strings and characters with escapes (good
 * and bad, and characters of several), float literals at the range edges, and error tokens (invisible and
 * unknown characters, invalid UTF-8, `**`, `1.+2`, a hex float without `p`, an unterminated comment,
 * unbalanced bidirectional formatting), among names, calls and assignments.
 */
export function genSourceText(c: Choices): bigint {
  const item = (): number[] => {
    const k = c.draw(9);
    if (k === 0n) return [0x22, ...text(genEscapeText(c)), 0x22];
    if (k === 1n) return [0x27, ...at(CHAR_BODIES, c.draw(9)), 0x27];
    if (k === 2n) {
      // A sign before a number is glued onto it, and its value reads past the sign.
      const sign = at(SIGNS, c.draw(4));
      return [...sign, ...(c.draw(1) !== 0n ? text(genFloatLiteral(c)) : a(String(c.draw(99))))];
    }
    if (k === 3n) return at(ERROR_TOKENS, c.draw(6));
    // Last, bidirectional controls (#43): an unbalanced chunk, a balanced one, an unbalanced block comment.
    if (k === 4n) return at(ODD_FORMS, c.draw(10));
    return at(PLAIN, c.draw(8));
  };
  const out: number[] = [];
  times(1n + c.draw(5), (i) => {
    if (i !== 0n) out.push(...at(SEPARATORS, c.draw(3)));
    out.push(...item());
  });
  return bytesInt(out);
}

// ---- Programs as trees (#746): jtree's templates, printed with a layout drawn from the same stream
//
// `genM4Program` builds trees (as Python's `gen_m5_run_program` and `gen_def_run_program` do). The
// printer brackets them, so no generator has to know what binds tighter or which operators would lex as
// one.

/** A number from 0 to `top`, as the printer and the trees take it. */
const d = (c: Choices, top: number): number => Number(c.draw(top));

/**
 * The program of these statements, printed: each on a line of its own, or after a `;`. A docstring
 * (#2076) always starts a line, which is where Julia reads one.
 */
export function program(c: Choices, statements: Tree[]): bigint {
  const lines: Tree[][] = [];
  for (const s of statements) {
    const last = lines[lines.length - 1];
    // `lines and not doc and c.draw(1)`: the draw only after a first line, and never for a docstring.
    if (last !== undefined && !(s instanceof Node && s.head === "doc") && d(c, 1)) last.push(s);
    else lines.push([s]);
  }
  const tree = new Node("toplevel", lines.map((x) => (x.length === 1 ? (x[0] as Tree) : new Node("toplevel-;", x))));
  return bytesInt(Buffer.from(source(tree, (top) => d(c, top)), "utf8"));
}

/**
 * Operands and the comparisons between them, `[a, "<", b]`. Julia reads `a < b == c` as one chain, so an
 * operand that is a comparison mostly joins this one, and is now and then bracketed: chains grow as deep
 * as the expression does. A comparison with a tuple stays apart, since in a chain the tuple would meet
 * the next operator too.
 */
export function comparison(c: Choices, parts: (Tree | string)[]): Tree {
  const row: (Tree | string)[] = [];
  for (const x of parts) {
    const joins = x instanceof Node && (x.head === "comparison" || (x.head === "call-i" && COMPARISON.has((x.children[1] as { text: string }).text)));
    if (joins && !x.children.some((y) => y instanceof Node && y.head.startsWith("tuple")) && d(c, 3) !== 3) row.push(...x.children);
    else row.push(x);
  }
  return template(row.length === 3 ? "(call-i ?x...)" : "(comparison ?x...)").fill(null, { x: row });
}

/**
 * A power's right side (#940): a number, a name, or a sum. Never a negative literal, bare or in brackets:
 * Julia gives `x^-1` a method of its own, `Base.literal_pow`, which Verne runs only for some powers yet
 * (#940, #793).
 */
export function exponent(c: Choices, name: () => Tree, operand: () => Tree): Tree {
  const k = d(c, 2);
  return k === 0 ? atom(String(d(c, 70))) : k === 1 ? name() : template("(call-i 0 + ?a)").fill(null, { a: operand() });
}

/**
 * `operand() op operand()`; more operands of a `+` or `*` now and then, which are one node in Julia's
 * tree (`a + b + c`); and chains of comparisons (`comparison`). `name()` makes a name for `^`'s right side
 * (`exponent`), so a generator with `^` gives it.
 */
export function infix(c: Choices, op: string, operand: () => Tree, name: (() => Tree) | null = null): Tree {
  if (LOGIC.includes(op)) return template(`(${op} ?a:x ?b:x)`).fill(() => operand());
  if (COMPARISON.has(op)) {
    const a = operand();
    return comparison(c, [a, op, operand()]);
  }
  if (op === "^") {
    const a = operand();
    return template("(call-i ?a ^ ?n)").fill(null, { a, n: exponent(c, name as () => Tree, operand) });
  }
  const operands = [operand(), operand()];
  while ((op === "+" || op === "*") && d(c, 5) === 5) operands.push(operand());
  return template("(call-i ?a ?op ?rest...)").fill(null, { a: operands[0] as Tree, op, rest: operands.slice(1) });
}

/** `f(args...)`: a prefix call when that is what Julia reads, as in `+(a)`. */
export function call(f: string, args: Tree[]): Tree {
  const head = PREFIX.has(f) && args.length === 1 ? "call-pre" : "call";
  return template(`(${head} ?f ?args...)`).fill(null, { f, args });
}

/** Whether a tree is an assignment. As a call's argument it would be a keyword argument (#307). */
export const assigns = (tree: Tree): tree is Node => tree instanceof Node && tree.head === "=";

/** A leaf's text (Python's `tree.text`, on a tree known to be a leaf). */
const leafText = (t: Tree | undefined): string => (t as { text: string }).text;

/**
 * Programs for M4's evaluator (#286): statements, as `;` or line breaks, of Int64, Bool and `nothing`
 * expressions over the builtins `eval` has, globals `x` and `y` (and `z`, never set), comparison chains,
 * `&&`, `||`, `begin` blocks, and `print` and `println`; half of them with floats, `/` and the
 * conversions. No wide literals or other functions: those are Unsupported, by design (#293).
 */
export function genM4Program(c: Choices): bigint {
  let ops = OPERATORS.m4prog as string[];
  // Not `&(..)`: Julia reads it as the old `ccall` address syntax, an error.
  let calls = ["div", "rem", "mod", "fld", "cld", "xor", "println", "print", "+", "*", "|"];
  // Half the programs have floats, `/` and the conversions.
  const withFloats = d(c, 1) === 1;
  if (withFloats) {
    ops = [...ops, "/"];
    calls = [...calls, "Float64", "Int64", "Bool"];
  }

  const literal = (): string => {
    const k = d(c, withFloats ? 11 : 8);
    if (k >= 9) return pick(c, ["1.5", "0.1", "5.0e-5", "1.0e300", "-0.0", "3.0"]);
    if (k < 7) return String(d(c, 20));
    return ["9223372036854775807", "-9223372036854775808", "4611686018427387904"][k - 7] as string;
  };

  // Each `fill` below takes its given values first (drawn before the holes it makes), then makes the rest.
  const expr = (depth: number): Tree => {
    const k = depth > 0 ? d(c, 10) : d(c, 2);
    const make = (): Filler => expr(depth - 1);
    if (k === 0) return atom(literal());
    if (k === 1) return atom(pick(c, ["x", "y", "x", "y", "x", "y", "true", "z"]));
    if (k === 2) return atom(pick(c, ["true", "false", "nothing"]));
    if (k === 3 || k === 4 || k === 5) return infix(c, pick(c, ops), () => expr(depth - 1), () => atom("x"));
    if (k === 6) return template("(call-pre ?op ?a:expr)").fill(make, { op: pick(c, ["-", "!", "~", "+"]) });
    if (k === 7) return template(pick(c, ["?a:expr", "(block-p ?a:expr)", "(block-p ?a:expr ?b:expr)"])).fill(make);
    if (k === 8) {
      const f = pick(c, calls);
      return call(f, args(depth - 1));
    }
    if (k === 9) {
      const a = expr(depth - 1);
      const b = expr(depth - 1);
      return comparison(c, [a, "<", b, "<=", expr(depth - 1)]);
    }
    return template("(= ?x ?a:expr)").fill(make, { x: pick(c, ["x", "y"]) });
  };

  /**
   * Up to three arguments, now and then a keyword one (#307), which no builtin takes. Each name once in a
   * call, since a repeated one is an error in Julia's lowering: an assignment that would repeat one is in
   * a block.
   */
  const args = (depth: number): Tree[] => {
    const names = ["x", "y"];
    const out: Tree[] = [];
    for (let i = d(c, 3); i > 0; i--) {
      let a = expr(depth);
      if (assigns(a)) {
        const at = names.indexOf(leafText(a.children[0]));
        if (at >= 0) names.splice(at, 1);
        else a = template("(block-p ?a)").fill(null, { a });
      } else if (names.length && d(c, 9) === 0) a = template("(= ?x ?a)").fill(null, { x: names.pop() as string, a });
      out.push(a);
    }
    return out;
  };

  const statement = (): Tree => {
    const k = d(c, 5);
    if (k < 2) {
      const x = pick(c, ["x", "y"]);
      return template("(= ?x ?a)").fill(null, { x, a: expr(d(c, 3)) });
    }
    if (k === 2) return call("println", args(d(c, 2)));
    if (k === 3) {
      const body: Tree[] = [];
      for (let i = 1 + d(c, 1); i > 0; i--) body.push(statement());
      return template("(block ?body...)").fill(null, { body });
    }
    return expr(d(c, 3));
  };

  // Most programs set `x` and `y` first, so that fewer stop at an UndefVarError.
  const first: Tree[] = [];
  if (d(c, 3) !== 0) {
    first.push(template("(= x ?a)").fill(null, { a: literal() }));
    // `pick(c, ["true", "false", literal()])`: the list's literal draws before the pick.
    const y = literal();
    first.push(template("(= y ?a)").fill(null, { a: pick(c, ["true", "false", y]) }));
  }
  const statements = [...first];
  for (let i = 1 + d(c, 4); i > 0; i--) statements.push(statement());
  return program(c, statements);
}

// ---- Programs as text, for ast's conversion (#296, #332, #656): M4's expressions and M5's statements,
// definitions, arguments, the rewrites of calls, names, generators and arrays, each built as text.
//
// These draw as Python does exactly, and Python builds a list's every entry before it draws the index
// (`[name(), name() + "'"][c.draw(1)]` draws two names first), so each such list is built whole here too,
// and indexed by `ix`, which raises where Python's indexing does.

/** `list[i]` as Python indexes, raising as Python does past either end (a replayed choice can be negative). */
export function ix<T>(list: readonly T[], i: bigint): T {
  const n = BigInt(list.length);
  if (i < -n || i >= n) throw new Error("IndexError: list index out of range");
  return list[Number(i < 0n ? n + i : i)] as T;
}

/** One of `choices`, drawn, raising past either end as Python's `pick` does. */
const choose = <T>(c: Choices, choices: readonly T[]): T => ix(choices, c.draw(choices.length - 1));

/** `count` drawn values of `f`, joined by `sep`: Python's `sep.join(f() for _ in range(count))`. */
function joined(count: bigint, sep: string, f: () => string): string {
  const out: string[] = [];
  for (let i = 0n; i < count; i++) out.push(f());
  return out.join(sep);
}

/** `text * n`, as Python repeats a string (none for `n` of 0 or less). */
const repeated = (text: string, n: bigint): string => (n > 0n ? text.repeat(Number(n)) : "");

/** Python's `hex`, `oct` and `bin` of an integer: the prefix after any sign. */
const radix = (n: bigint, prefix: string, base: number): string => (n < 0n ? `-${prefix}${(-n).toString(base)}` : `${prefix}${n.toString(base)}`);

/** Text's UTF-8 bytes as one number (Python's `int.from_bytes(text, "big")`). */
const textInt = (s: string): bigint => bytesInt(a(s));

/** One of M4's expressions, nested `depth` deep. */
export function m4Expr(c: Choices, depth: bigint): string {
  const expr = (dd: bigint) => m4Expr(c, dd);
  const k = depth > 0n ? c.draw(9) : c.draw(3);
  if (k === 0n) {
    // Decimal most often; hex, octal and binary (#308) now and then.
    const n = c.draw(1000);
    // Within 64 bits: Julia makes a wider one a `@uint128_str` macro call, which ast doesn't (#293).
    return ix([String(n), String(n), String(n), radix(n, "0x", 16), radix(n, "0o", 8), radix(n, "0b", 2), radix(n * 2n ** 50n, "0x", 16)], c.draw(6));
  }
  if (k === 1n) return ix(["x", "y", "zz", "f"], c.draw(3));
  if (k === 2n) return ix(["true", "false", "nothing"], c.draw(2));
  if (k === 3n || k === 4n) {
    const op = choose(c, OPERATORS.m4expr as string[]);
    const sp = c.draw(1) !== 0n ? " " : "";
    return expr(depth - 1n) + sp + op + sp + expr(depth - 1n);
  }
  // In parentheses: `+` then `+(x;)` would lex as the `++` operator's call.
  if (k === 5n) return `(${ix(["-", "!", "+"], c.draw(2))}${expr(depth - 1n)})`;
  if (k === 6n) {
    // Parentheses, and now and then a block in them, `(a; b)`, whose parse holds a TOMBSTONE (#308).
    const inner = joined(BigInt(ix([1, 1, 1, 2, 3], c.draw(4))), "; ", () => expr(depth - 1n));
    return `(${inner}${c.draw(7) === 0n ? ";" : ""})`;
  }
  if (k === 7n) {
    // Arguments, now and then a keyword one, bare or in parentheses (`kw` in Julia's Expr, #307).
    const argument = (): string => {
      if (c.draw(4) === 0n) {
        const kw = `${ix(["x", "y"], c.draw(1))} = ${expr(depth - 1n)}`;
        return c.draw(1) !== 0n ? `(${kw})` : kw;
      }
      return expr(depth - 1n);
    };
    const positional = joined(c.draw(3), ", ", argument);
    if (c.draw(4) === 0n) {
      // Parameters after a `;` (#327): Julia's Expr has them second, `kw` inside.
      const all = [`x = ${expr(depth - 1n)}`, expr(depth - 1n), `y = ${expr(depth - 1n)}`];
      return `f(${positional}; ${pySliceTo(all, 1n + c.draw(2)).join(", ")})`;
    }
    return `f(${positional})`;
  }
  const first = expr(depth - 1n);
  const second = expr(depth - 1n);
  return `${first} < ${second} <= ${expr(depth - 1n)}`;
}

/** `list[:stop]`, as Python slices: a negative `stop` counts from the end. */
function pySliceTo<T>(list: readonly T[], stop: bigint): T[] {
  const n = BigInt(list.length);
  let s = stop < 0n ? stop + n : stop;
  if (s < 0n) s = 0n;
  if (s > n) s = n;
  return list.slice(0, Number(s));
}

/**
 * M4's expressions (#23, #284): integers (decimal, hex, octal, binary), names, `true`, `false`, `nothing`,
 * arithmetic, comparisons and their chains, `!`, unary minus, `&&`, `||`, parentheses and blocks in them,
 * calls and assignment, as statements separated by `;` or a line break. Floats wait for the evaluator's
 * rounding (#289).
 */
export function genM4Expr(c: Choices): bigint {
  let out = "";
  for (let i = 0n, n = 1n + c.draw(2); i < n; i++) {
    if (i !== 0n) out += ix(["; ", "\n"], c.draw(1));
    if (c.draw(3) === 0n) out += `${ix(["x", "y"], c.draw(1))} = `;
    out += m4Expr(c, c.draw(4));
  }
  return textInt(out);
}

/**
 * M5's statements (#332) around M4's expressions: `if`/`elseif`/`else`, `?:`, `while`, `for` (with `=`,
 * `in` or `∈`, and several iterations), `let`, `begin`, compound assignment, `local`, `global`, `break`
 * and `continue`, nested, separated by `;` or line breaks. Half are M4's programs, as before.
 */
export function genM5Program(c: Choices): bigint {
  if (c.draw(1) !== 0n) return genM4Expr(c);
  const name = () => ix(["x", "y", "i", "zz"], c.draw(3));
  const expr = () => m4Expr(c, c.draw(2));
  // `[a, b][c.draw(1)]`: both are built before the draw.
  const nameOrSet = () => {
    const both = [name(), `${name()} = ${expr()}`];
    return ix(both, c.draw(1));
  };

  const block = (depth: bigint): string => {
    const sep = ix(["; ", "\n"], c.draw(1));
    return c.draw(5) !== 0n ? joined(c.draw(2), sep, () => stmt(depth)) : "";
  };

  const stmt = (depth: bigint): string => {
    const k = depth > 0n ? c.draw(12) : 0n;
    if (k <= 1n) return expr();
    if (k === 2n) {
      let s = `if ${expr()}\n${block(depth - 1n)}`;
      for (let i = 0n, n = c.draw(1) !== 0n ? c.draw(2) : 0n; i < n; i++) s += `\nelseif ${expr()}\n${block(depth - 1n)}`;
      if (c.draw(1) !== 0n) s += `\nelse\n${block(depth - 1n)}`;
      return `${s}\nend`;
    }
    if (k === 3n) {
      const a = expr();
      const b = expr();
      return `(${a} ? ${b} : ${expr()})`;
    }
    if (k === 4n) {
      const cond = expr();
      return `while ${cond}\n${block(depth - 1n)}\nend`;
    }
    if (k === 5n) {
      const spec = () => {
        const n = name();
        const how = ix([" = ", " in ", " \u2208 "], c.draw(2));
        return n + how + expr();
      };
      const specs = joined(c.draw(3) === 0n ? 2n : 1n, ", ", spec);
      return `for ${specs}\n${block(depth - 1n)}\nend`;
    }
    if (k === 6n) {
      const binds = joined(c.draw(2), ", ", nameOrSet);
      return `let ${binds}\n${block(depth - 1n)}\nend`;
    }
    if (k === 7n) return `begin\n${block(depth - 1n)}\nend`;
    if (k === 8n) {
      const op = choose(c, ASSIGN_OPS.m5prog as string[]);
      const n = name();
      return `${n} ${op}= ${expr()}`;
    }
    if (k === 9n) {
      const word = ix(["local ", "global "], c.draw(1));
      return word + joined(1n + c.draw(1), ", ", nameOrSet);
    }
    if (k === 10n) return ix(["break", "continue"], c.draw(1));
    const n = name();
    return `${n} = ${expr()}`;
  };

  const sep = ix(["; ", "\n"], c.draw(1));
  return textInt(joined(1n + c.draw(2), sep, () => stmt(1n + c.draw(2))));
}

/**
 * Function definitions (#656), for ast's conversion: `function f(args) body end`, the short form
 * `f(args) = body` (whose body JuliaSyntax wraps in a block unless it is one), `function f end`, with
 * arguments plain or annotated (`x::Int`), a return type, `return` with a value or alone (`(return
 * nothing)`, #296 layer 6), and calls; the bodies M4's expressions or M5's statements. And type
 * definitions (#740): `abstract type`, with and without a supertype, and `struct` and `mutable struct`,
 * with fields plain or typed, on one line or several, some with docstrings (spliced, layer 6). A
 * definition may have a docstring (`Core.@doc`'s call, layer 6).
 */
export function genDefProgram(c: Choices): bigint {
  const fname = () => ix(["f", "g", "+", "h2"], c.draw(3));
  const arg = () => ix(["x", "y", "x::Int", "y::Any", "z::T"], c.draw(4));
  const expr = () => m4Expr(c, c.draw(2));

  const sig = (): string => {
    const name = fname();
    const head = name === "+" && c.draw(1) !== 0n ? `(${name})` : name;
    const s = `${head}(${joined(c.draw(3), ", ", arg)})`;
    return c.draw(3) === 0n ? `${s}::Int` : s;
  };

  const body = (): string => {
    const k = c.draw(4);
    if (k === 4n) return ix(["return", "x; return"], c.draw(1));
    if (k === 0n) return `return ${expr()}`;
    if (k === 1n) {
      const e = expr();
      return `begin ${e}; ${expr()} end`;
    }
    if (k === 2n) {
      const e = expr();
      return `(${e}; ${expr()})`;
    }
    return expr();
  };

  const typedef = (): string => {
    const t = ix(["S", "P", "Shape", "Shape"], c.draw(3));
    const sup = ix(["", " <: Any", " <: Integer", " <: S"], c.draw(3));
    if (c.draw(1) === 0n) return `abstract type ${t}${sup} end`;
    const word = ix(["struct ", "mutable struct "], c.draw(1));
    const fsep = ix(["; ", "\n"], c.draw(1));
    // A docstring before a field needs a newline after it.
    const doc = () => (fsep === "\n" ? ix(["", '"doc"\n', '"""\n  d\n  """\n', '"d $x"\n'], c.draw(3)) : "");
    const field = () => {
      const d0 = doc();
      return d0 + ix(["a", "b::Int", "c::T", "d::Any"], c.draw(3));
    };
    return `${word}${t}${sup}${joined(c.draw(2), "", () => fsep + field())}${fsep}end`;
  };

  const stmt = (): string => {
    const k = c.draw(6);
    if (k === 6n) {
      // A docstring before a definition: `Core.@doc`'s call on both.
      const doc = ix(['"doc"\n', '"doc" ', '"""\ndoc\n"""\n'], c.draw(2));
      const what = ix([typedef, () => `${sig()} = ${body()}`, () => fname()], c.draw(2));
      return doc + what();
    }
    if (k === 4n) return typedef();
    if (k === 0n) {
      const s = sig();
      return `function ${s}\n${body()}\nend`;
    }
    if (k === 1n) {
      const s = sig();
      return `function ${s} ${body()} end`;
    }
    if (k === 2n) {
      const s = sig();
      return `${s} = ${body()}`;
    }
    if (k === 3n) return `function ${fname()} end`;
    const f = fname();
    return `${f}(${joined(c.draw(2), ", ", expr)})`;
  };

  const sep = ix(["; ", "\n"], c.draw(1));
  return textInt(joined(1n + c.draw(2), sep, stmt));
}

/** A name of ast's programs: `a`, `b`, `x` or `y1`. */
const astName = (c: Choices) => ix(["a", "b", "x", "y1"], c.draw(3));

/**
 * Arguments fixed by their head's row (#296 layer 2), for ast's conversion: calls, `ref`, `curly`,
 * `tuple`, `vect` and `braces`, with `=` arguments (bare and in parentheses), and `parameters` after one
 * `;` or several (JuliaSyntax nests them from the end).
 */
export function genArgsProgram(c: Choices): bigint {
  const name = () => astName(c);

  const atom = (): string => {
    const k = c.draw(4);
    if (k === 4n) return `g(${name()})`;
    return ix([name(), "1", "2.5", "(x + 1)"], k);
  };

  const arg = (): string => {
    const k = c.draw(4);
    if (k === 3n) {
      const n = name();
      return `${n} = ${atom()}`;
    }
    if (k === 4n) {
      const n = name();
      return `(${n}=${atom()})`;
    }
    return atom();
  };

  const params = (): string => joined(c.draw(2), "", () => `; ${joined(c.draw(2), ", ", arg)}`);

  const stmt = (): string => {
    let pos = joined(c.draw(3), ", ", arg);
    const k = c.draw(5);
    if (k === 0n) return `f(${pos}${params()})`;
    // A `;` in brackets after a name makes a `typed_vcat`, so `ref` has no `parameters`.
    if (k === 1n) return `${name()}[${pos}]`;
    if (k === 2n) return `T{${pos}${params()}}`;
    if (k === 3n) {
      const comma = pos && c.draw(1) !== 0n ? "," : "";
      return `(${pos}${comma}${params()})`;
    }
    // `[;]` and `[; x]` are `ncat`s (layer 5), so `vect` and `braces` have an argument first.
    pos = pos || atom();
    if (k === 4n) return `[${pos}${params()}]`;
    return `{${pos}${params()}}`;
  };

  const sep = ix(["; ", "\n"], c.draw(1));
  return textInt(joined(1n + c.draw(2), sep, stmt));
}

/**
 * The rewrites of calls (#296 layer 3), for ast's conversion: a prefix `dotcall` (`f.(x; k=1)`) and an
 * operator's (`x .+ y`, `.!x`), postfix `'` and `'ᵀ`, juxtaposition (`2x`), `.op=`, comparisons with
 * dotted operators, a one-argument `.` first in a call or `curly` (in parentheses or not) and elsewhere,
 * and `do` blocks after calls, with `parameters` and nested in another call; and `QuoteNode`s (layer 6):
 * `a.b`'s name, also called (`f.a(x)`) or quoted already (`x.:y`), and quotes of names, literals,
 * expressions and dotted operators, coalesced (`:(.=)`, `:.+`) or not (`:(.+)`).
 */
export function genCallProgram(c: Choices): bigint {
  const name = () => astName(c);
  const dotOp = () => ix(["+", "*", "-", "==", "<", "|>", "\\", "^"], c.draw(7));

  const atom = (): string => {
    const k = c.draw(5);
    if (k === 4n) return `g(${name()})`;
    if (k === 5n) return `(${name()} + 1)`;
    const n = name();
    return ix([n, "1", "2.5", `${name()}'`], k);
  };

  const args = (): string => {
    const pos: string[] = [];
    for (let i = 0n, n = c.draw(2); i < n; i++) pos.push(atom());
    if (c.draw(2) === 0n) {
      const n = name();
      pos.push(`${n}=${atom()}`);
    }
    let text = pos.join(", ");
    if (c.draw(2) === 0n) {
      const n = name();
      text += `; ${n}=${atom()}`;
    }
    return text;
  };

  const doBlock = (): string => {
    const n1 = name();
    const n2 = name();
    const n3 = name();
    const n4 = name();
    const n5 = name();
    const params = ix(["", ` ${n1}`, ` ${n2}, ${n3}`, ` (${n4}, ${n5})`], c.draw(3));
    return ` do${params}\n ${atom()}\nend`;
  };

  const quoted = (): string => {
    const k = c.draw(3);
    if (k === 0n) return ix(["a.b", "a.b.c", "x.:y", "x.:(.+)", "x.:(.=)", "a.$b", 'a."b"', "A.B.y1"], c.draw(7));
    if (k === 1n) {
      const a1 = name();
      const a2 = name();
      return `${a1}.${a2}(${args()})`;
    }
    if (k === 2n) {
      const n1 = name();
      const n2 = name();
      const n3 = name();
      const n4 = name();
      const at1 = atom();
      return `:${ix([n1, "1", "2.5", "true", `(${n2})`, `(${n3}.b)`, `(:${n4})`, '"s"', "'c'", `(${at1} + 1)`], c.draw(9))}`;
    }
    // A dotted operator: a syntactic one's (`.=`, `.&&`) is coalesced, in parentheses too.
    const op = ix(["=", "&&", "||", ":=", "+", "-", "~", "==", "::"], c.draw(8));
    return ix([`:(.${op})`, `:.${op}`, `f(:(.${op}))`, `:(.${op})(1)`], c.draw(3));
  };

  const expr = (): string => {
    const k = c.draw(13);
    if (k === 12n) return quoted();
    if (k === 0n) return `f.(${args()})`;
    if (k === 1n) {
      const x = atom();
      const op = dotOp();
      return `${x} .${op} ${atom()}`;
    }
    if (k === 2n) {
      const op = ix([".!", ".-", ".+", ".\u221a"], c.draw(3));
      return op + atom();
    }
    if (k === 3n) {
      // `'ᵀ` is a postfix operator other than the adjoint.
      const x = atom();
      return x + ix(["'", "''", "'\u1d40"], c.draw(2));
    }
    if (k === 4n) {
      const coef = ix(["2", "3"], c.draw(1));
      const n1 = name();
      const n2 = name();
      const n3 = name();
      const n4 = name();
      return coef + ix([n1, `(${n2} + 1)`, `${n3}'`, `${n4}^2`], c.draw(3));
    }
    if (k === 5n) {
      const n1 = name();
      const n2 = name();
      const lhs = ix([n1, `${n2}[1]`], c.draw(1));
      const op = ix(["+", "*", "-", "^"], c.draw(3));
      return `${lhs} .${op}= ${atom()}`;
    }
    if (k === 6n) {
      const ops = ["<", ".<", "==", ".==", "<=", ".!="];
      const x = atom();
      return x + joined(1n + c.draw(2), "", () => {
        const op = ix(ops, c.draw(5));
        return ` ${op} ${atom()}`;
      });
    }
    if (k === 7n) {
      const op = dotOp();
      const x = atom();
      return `.${op}(${x}, ${atom()})`;
    }
    if (k === 8n) {
      const op = dotOp();
      const x = atom();
      return `(.${op})(${x}, ${atom()})`;
    }
    if (k === 9n) return ix(["f(.+)", "T{.+}", "(.+)", ".*", "x = .-", "f.(.+)", "T{(.+)}"], c.draw(6));
    if (k === 10n) {
      const a1 = args();
      return `f(${a1})${doBlock()}`;
    }
    if (k === 11n) {
      const a1 = args();
      return `h(f(${a1})${doBlock()})`;
    }
    // A call of no arguments but its `do` block. (`f(x, y -> y)`, whose `->` is no `do` block, waits on
    // layer 4's `->`: ast's test has it.)
    return `f()${doBlock()}`;
  };

  const sep = ix(["; ", "\n"], c.draw(1));
  return textInt(joined(1n + c.draw(2), sep, expr));
}

/** An atom of ast's programs: a name, `1`, a call or a sum. Python builds the list (three names) before it draws. */
function astAtom(c: Choices): string {
  const n1 = astName(c);
  const n2 = astName(c);
  const n3 = astName(c);
  return ix([n1, "1", `g(${n2})`, `(${n3} + 1)`], c.draw(3));
}

/**
 * Names and definitions (#296 layer 4), for ast's conversion: macro calls (`@m`, `@.`, with and without
 * parentheses, with a `do` block), `var"…"`, `module` and `baremodule`, `local` and `global` with `const`
 * or a tuple, `import` and `using` paths, `where` with braces, `->` with each shape of arguments, the
 * anonymous `function (xs...)`, and `try` with each set of clauses.
 */
export function genNameProgram(c: Choices): bigint {
  const name = () => astName(c);
  const atom = () => astAtom(c);
  // `n` names, drawn in order (Python's list of `name()` calls, built before its index is drawn).
  const names = (n: number) => Array.from({ length: n }, name);

  const macro = (): string => {
    // Through a dotted name, Julia quotes the macro's name: `(. A (QuoteNode @m))` (layer 6).
    const m = ix(["@m", "@.", "@show", "@A.m", "A.@m", "@A.B.m", "A.@.", "@A.:m"], c.draw(7));
    const k = c.draw(4);
    if (k === 4n) {
      // String and command macros, through a dotted name too (``A.c`a` `` keeps Julia's `Core.@cmd` call,
      // a `GlobalRef`, layer 6), and bare commands.
      const quote = ix(['"', "`", '"""', "```"], c.draw(3));
      let prefix: string;
      if (quote === "`" || quote === "```") {
        const [n1, n2] = names(2) as [string, string];
        prefix = ix([n1, `A.${n2}`, ""], c.draw(2));
      } else prefix = name();
      return prefix + quote + ix(["a", "x y", "a\\b", "", "ls $x"], c.draw(4)) + quote;
    }
    if (k === 0n) return m;
    if (k === 1n) return `${m} ${joined(1n + c.draw(1), " ", atom)}`;
    let args = joined(c.draw(2), ", ", atom);
    if (c.draw(2) === 0n) {
      const n = name();
      args += `; ${n}=${atom()}`;
    }
    let doPart = "";
    if (k === 3n) {
      const n = name();
      doPart = ` do ${n}\n ${atom()}\nend`;
    }
    return `${m}(${args})${doPart}`;
  };

  const path = (): string => {
    const dots = ix(["", ".", ".."], c.draw(2));
    return dots + joined(1n + c.draw(2), ".", () => name().toUpperCase());
  };

  const arrow = (): string => {
    const n = names(15);
    const p = (i: number) => n[i] as string;
    const left = ix(
      [p(0), `(${p(1)})`, `(${p(2)},)`, `(${p(3)}, ${p(4)})`, `(${p(5)}; ${p(6)}=1)`, `(${p(7)};)`, `(;${p(8)}=1)`, "()", `(${p(9)}...)`,
        `(${p(10)}...; ${p(11)}=1)`, `${p(12)}::Int`, `(${p(13)}; ${p(14)})`],
      c.draw(11),
    );
    const a1 = atom();
    const a2 = atom();
    const body = ix([a1, `begin ${a2} end`], c.draw(1));
    const k = c.draw(2);
    if (k === 0n) return `${left} -> ${body}`;
    if (k === 1n) return `f(${atom()}, ${left} -> ${body})`;
    return `g = ${left} -> ${body}`;
  };

  const tryStmt = (): string => {
    const n1 = name();
    const a1 = atom();
    const a2 = atom();
    let clauses = ix([`\ncatch ${n1}\n ${a1}`, `\ncatch\n ${a2}`, ""], c.draw(2));
    if (clauses && c.draw(1) !== 0n) clauses += `\nelse\n ${atom()}`;
    if (!clauses || c.draw(1) !== 0n) clauses += `\nfinally\n ${atom()}`;
    return `try\n ${atom()}${clauses}\nend`;
  };

  const stmt = (): string => {
    const k = c.draw(10);
    if (k === 8n) return arrow();
    if (k === 9n) return tryStmt();
    if (k === 10n) {
      const [n1, n2, n3, n4, n5, n6] = names(6) as [string, string, string, string, string, string];
      const sig = ix([`(${n1}...)`, `(${n2}...,)`, `(${n3})`, `(${n4}, ${n5})`, `(${n6}::Int...)`], c.draw(4));
      return `function ${sig}\n ${atom()}\nend`;
    }
    if (k === 7n) {
      const n = name();
      return `${n} where ${ix(["T", "{T}", "{T, S}"], c.draw(2))}`;
    }
    if (k === 0n) return macro();
    if (k === 1n) {
      const n = name();
      return ix([`var"${n}"`, 'var"x y" + 1', 'f(var"a")'], c.draw(2));
    }
    if (k === 2n) {
      const body = joined(c.draw(2), "; ", atom);
      return `${ix(["module", "baremodule"], c.draw(1))} M\n${body}\nend`;
    }
    if (k === 3n) {
      const scope = ix(["local", "global"], c.draw(1));
      const j = c.draw(3);
      if (j === 0n) {
        const n = name();
        return `${scope} const ${n} = ${atom()}`;
      }
      if (j === 1n) return `${scope} (${joined(c.draw(2), ", ", name)})`;
      if (j === 2n) return `${scope} ${joined(1n + c.draw(1), ", ", name)}`;
      const n = name();
      return `${scope} ${n} = ${atom()}`;
    }
    if (k === 4n) {
      const j = c.draw(3);
      if (j === 0n) return `import ${path()}`;
      if (j === 1n) {
        const p = path();
        return `using ${p}: ${joined(1n + c.draw(1), ", ", name)}`;
      }
      if (j === 2n) {
        const p = path();
        return `import ${p} as ${name()}`;
      }
      const p = path();
      return `import ${p}, ${path()}`;
    }
    const params = ix(["T", "{T}", "{T, S}", "{T <: Int}", "{T, S; U}", "{}"], c.draw(5));
    if (k === 5n) {
      const n = name();
      return `f(${n}) where ${params} = ${atom()}`;
    }
    if (k === 6n) {
      const n = name();
      return `function f(${n}::T) where ${params}\n ${atom()}\nend`;
    }
    return `${name()} where ${params}`;
  };

  const sep = ix(["; ", "\n"], c.draw(1));
  return textInt(joined(1n + c.draw(2), sep, stmt));
}

/**
 * Generators and n-d arrays (#296 layer 5), for ast's conversion: generators and comprehensions (bare,
 * in brackets, typed, as a call's argument) with one to three `for`s of one or two specs each (`in`, `=`
 * or `∈`, over a name or a tuple), an `if` after a `for`'s specs; and `ncat`, `nrow` and `typed_ncat`,
 * from runs of `;` of each depth between rows, a trailing run, and the empty ones.
 */
export function genGenProgram(c: Choices): bigint {
  const name = () => astName(c);
  const atom = () => astAtom(c);

  const spec = (): string => {
    const n1 = name();
    const n2 = name();
    const n3 = name();
    const lhs = ix([n1, `(${n2}, ${n3})`], c.draw(1));
    const how = ix([" in ", " = ", " \u2208 "], c.draw(2));
    const n4 = name().toUpperCase();
    return lhs + how + ix([n4, "1:3"], c.draw(1));
  };

  const forPart = (): string => {
    let text = ` for ${joined(1n + c.draw(1), ", ", spec)}`;
    if (c.draw(2) === 0n) text += ` if ${atom()}`;
    return text;
  };

  const generator = (): string => {
    const first = atom();
    const inner = first + joined(1n + c.draw(2), "", forPart);
    return ix([`(${inner})`, `[${inner}]`, `T[${inner}]`, `f(${inner})`, `sum(${inner})`], c.draw(4));
  };

  const array = (): string => {
    const k = c.draw(9);
    if (k === 9n) return ix(["[;;]", "[;;;]", "[1;;]", "T[;;]", "[1 2;;;]", "[;]"], c.draw(5));
    // A row written with spaces is along the second dimension already, so `;;` can't follow it.
    const wide = c.draw(1) === 0n;
    const depths = wide ? [1n, 3n, 4n] : [1n, 2n, 3n, 4n];
    const row = () => joined(1n + (wide ? c.draw(1) : 0n), " ", atom);
    const items = [row()];
    for (let i = 0n, n = 1n + c.draw(3); i < n; i++) {
      items.push(repeated(";", choose(c, depths)));
      items.push(row());
    }
    const sep = ix([" ", ""], c.draw(1));
    let text = items.join(sep);
    if (c.draw(3) === 0n) text += repeated(";", wide ? 3n : 2n + c.draw(1));
    return `${ix(["", "T", "Int"], c.draw(2))}[${text}]`;
  };

  const sep = ix(["; ", "\n"], c.draw(1));
  return textInt(joined(1n + c.draw(2), sep, () => ix([generator, array], c.draw(1))()));
}

/** The generators by the names operations use, of those ported (Python's `common.GENERATORS` has the rest). */
export const GENERATORS: Record<string, Generator> = {
  int: genInt,
  nat: genNat,
  word: genWord,
  shift: genShift,
  exponent: genExponent,
  f64any: genF64Any,
  floatlit: genFloatLiteral,
  source: genSourceText,
  // ast's generators use these too (in Python); registered here since syntax.py went (#1983), so the case
  // server's `gen` check keeps them equal to common.py's.
  esctext: genEscapeText,
  charlit: genCharLiteral,
  chartext: genCharText,
  // Also eval's (through genF64Print and genIntNear); registered here while Python's copies stay, where the `gen` check reaches them.
  f64bits: genF64Bits,
  intnear: genIntNear,
  f64print: genF64Print,
  // check_coverage.py and difftest_test.py's ProgramsTest use M4's programs too (in Python), so they are
  // common's on both sides since eval.py went (#1989).
  m4prog: genM4Program,
  // ast's programs (#1990), registered in common's table on both sides, so the `gen` check holds each to its Python copy.
  m4expr: genM4Expr,
  m5prog: genM5Program,
  defprog: genDefProgram,
  argsprog: genArgsProgram,
  callprog: genCallProgram,
  nameprog: genNameProgram,
  genprog: genGenProgram,
  base: genBase,
  precision: genPrecision,
};
