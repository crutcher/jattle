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
import { PyRandom } from "../pyrandom.ts";

/** The stream of choices of one case: drawn at random, or replayed from a stream given (`difftest.py`'s `Choices`). */
export class Choices {
  /** The most choices a case takes; past it every draw is 0. The same as `crates/rattle/check`'s. */
  static readonly LIMIT = 8192;
  readonly made: bigint[] = [];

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

/** The generators by the names operations use, of those ported (Python's `common.GENERATORS` has the rest). */
export const GENERATORS: Record<string, Generator> = {
  int: genInt,
  nat: genNat,
  word: genWord,
  shift: genShift,
  exponent: genExponent,
  base: genBase,
  precision: genPrecision,
};
