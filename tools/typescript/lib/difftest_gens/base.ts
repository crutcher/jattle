/**
 * base's difftest generators and operations (#1981; ported from `tools/python/difftest_gens/base.py`):
 * what only base's operations reach, then `GENERATORS` and `CRATE`, one entry a line. What other crates
 * use too is in `common.ts`.
 */
import { cratePath } from "../crate_dirs.ts";
import {
  at,
  type Choices,
  edgyWord,
  F64_EDGES,
  f64Bits,
  type Generator,
  genF64Any,
  genF64Bits,
  genInt,
  type OperandsGenerator,
  pyMod,
  W,
} from "./common.ts";
import type { Crate } from "./index.ts";

/** An Int64 shift count as a word: small, around 64, negative (shifting the other way), or any. */
export function genShiftCount(c: Choices): bigint {
  const k = c.draw(3);
  if (k === 0n) return c.draw(70);
  if (k === 1n) return W - 1n - c.draw(70);
  if (k === 2n) return at([63n, 64n, 65n, 127n, 128n], c.draw(4));
  return edgyWord(c);
}

/**
 * The fixed-width integers (#1645): a type's code (0 UInt8, 1 Int8, … 8 UInt128, 9 Int128); a word of
 * up to 128 bits, an edge of some width about half the time (each side cuts it to the type's width);
 * and a signed shift count, small, around a width, or large.
 */
export const FIXED_EDGES = [
  ...new Set(
    [8n, 16n, 32n, 64n, 128n].flatMap((k) => {
      const half = 1n << (k - 1n);
      return [0n, 1n, 2n, half - 1n, half, half + 1n, (1n << k) - 1n, (1n << k) - 2n];
    }),
  ),
].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));

export const genFixKind = (c: Choices): bigint => c.draw(9);

export function genFixWord(c: Choices): bigint {
  const pick = c.draw(3);
  if (pick === 0n) return at(FIXED_EDGES, c.draw(FIXED_EDGES.length - 1));
  if (pick === 1n) return c.draw(300);
  return c.draw((1n << at([8n, 16n, 32n, 64n, 128n], c.draw(4))) - 1n);
}

/** A type's code in base's `y…` operations (#1645, layer 3): the ten fixed-width types, then 10 for `Bool`. */
export const genIntKind = (c: Choices): bigint => c.draw(10);

export function genFixCount(c: Choices): bigint {
  const k = c.draw(3);
  let n: bigint;
  if (k === 0n) n = c.draw(20);
  else if (k === 1n) n = at([7n, 8n, 9n, 15n, 16n, 17n, 31n, 32n, 33n, 63n, 64n, 65n, 127n, 128n, 129n], c.draw(14));
  else if (k === 2n) n = c.draw(1000);
  else n = c.draw((1n << 63n) - 1n);
  return c.draw(1) !== 0n ? -n : n;
}

/**
 * A Float64's bits, often a whole number: small ones, ones near ±2^63 (where Int64(x) stops), and
 * halves; otherwise any of genF64Bits'.
 */
export function genF64Whole(c: Choices): bigint {
  const k = c.draw(3);
  let v: number;
  if (k === 0n) v = Number(c.draw(2000) - 1000n);
  else if (k === 1n) {
    const p63 = 1n << 63n;
    v = Number(at([p63, -p63, p63 - 1024n, -p63 + 1024n, 1n << 62n, 1n << 53n, (1n << 53n) + 2n], c.draw(6)));
  } else if (k === 2n) v = Number(c.draw(2000) - 1000n) + 0.5;
  else return genF64Bits(c);
  return f64Bits(v);
}

/** Python's `2.0 ** e` for a whole `e`, exactly. */
const twoTo = (e: bigint) => (e >= 0n ? Number(1n << e) : 1 / Number(1n << -e));

/**
 * A Float64's bits where rounding to a whole number is decided: a whole number, a half, or a step
 * either side, at any scale up to 2^54 (halves stop at 2^52, whole steps at 2^53), either sign, and
 * zeros' and 0.5's neighbours; otherwise any of genF64Any's.
 */
export function genF64Round(c: Choices): bigint {
  const k = c.draw(3);
  if (k === 3n) return genF64Any(c);
  let v: number;
  if (k === 0n) {
    const whole = Number(c.draw(1n << c.draw(54)));
    v = whole + at([0.0, 0.5, 0.25, 0.75], c.draw(3));
  } else if (k === 1n) {
    v = at(
      [0.5, 0.49999999999999994, 0.5000000000000001, 1.5, 2.5, 2 ** 52 + 1, 2 ** 52 - 0.5, 2 ** 53 - 1, 2 ** 53, 5e-324, 2.2250738585072014e-308, 0.0],
      c.draw(11),
    );
  } else {
    const m = Number(c.draw(1n << 20n));
    v = m * twoTo(-c.draw(30));
  }
  let bits = f64Bits(v);
  bits = pyMod(bits + at([0n, 0n, 1n, -1n], c.draw(3)), 1n << 63n);
  return bits | (c.draw(1) << 63n);
}

/**
 * A Float64's bits for narrowing to Float32: near Float32's halfway points, its subnormals, overflow
 * (3.4028235677973366e38 and up) and underflow, or NaN payloads with low and high bits; otherwise any
 * of genF64Any's.
 */
export function genF64Narrow(c: Choices): bigint {
  const k = c.draw(3);
  if (k === 3n) return genF64Any(c);
  let bits: bigint;
  if (k === 0n) {
    // A float with 25 to 30 significant bits, so that some sit on a Float32 halfway point.
    const field = at([1023n - 149n, 1023n - 127n, 1023n - 126n, 1023n, 1023n + 127n, 1023n + 128n, 1023n - 150n], c.draw(6)) + c.draw(4) - 2n;
    bits = (field << 52n) | (pyMod(edgyWord(c), 1n << 30n) << 22n);
    bits += at([0n, 1n, -1n], c.draw(2));
  } else if (k === 1n) {
    bits = f64Bits(at([3.4028235677973366e38, 3.4028234663852886e38, 3.4028235e38, 1.401298464324817e-45, 7.006492321624085e-46, 1.1754943508222875e-38], c.draw(5)));
    bits += at([0n, 1n, -1n], c.draw(2));
  } else {
    const high = c.draw(1) << 51n;
    bits = (0x7ffn << 52n) | high | (pyMod(edgyWord(c), 1n << 51n) || 1n);
  }
  return pyMod(bits, 1n << 63n) | (c.draw(1) << 63n);
}

/**
 * A Float64's bits for `fma`'s operands: near 1 (so that a product and a third operand cancel often),
 * near 2^-511 (so that products are subnormal), near 2^511 (so that they overflow), with edgy or any
 * digits and either sign; otherwise any of genF64Any's.
 */
export function genF64Fma(c: Choices): bigint {
  const k = c.draw(3);
  if (k === 3n) return genF64Any(c);
  const field = at([1023n, 512n, 1534n], k) + c.draw(6) - 3n;
  const digits = c.draw(1) !== 0n ? pyMod(edgyWord(c), 1n << 52n) : c.draw((1n << 52n) - 1n);
  return (c.draw(1) << 63n) | (field << 52n) | digits;
}

/**
 * The operands of `x^n` (#793): a Float64's bits and an Int64 word, for `n` from -2^12 to 3 * 2^13,
 * where Julia powers by squaring. `x` is drawn after `n`, so that most results are finite and normal:
 * e^(u/|n|) for `u` over binary64's range, or from ±[0.5, 2), any bits, or an edge value.
 */
export function genPowOperands(c: Choices): bigint[] {
  let n: bigint;
  if (c.draw(9) < 3n) n = c.draw(80) - 40n;
  else if (c.draw(19) === 0n) n = at([24576n, 24575n, -4096n, -4095n, 1024n, -1024n, 8192n, -2048n], c.draw(7));
  else n = c.draw(24576 + 4096) - 4096n;
  const word = pyMod(n, W);
  const k = c.draw(19);
  const part = 1n << 53n;
  let x: number;
  if (k < 9n) {
    const size = Math.max(1, Math.abs(Number(n)));
    x = Math.exp(((Number(c.draw(part)) / Number(part)) * 1454 - 745) / size);
  } else if (k < 14n) x = 0.5 + 1.5 * (Number(c.draw(part)) / Number(part));
  else if (k < 19n) return [c.draw(W - 1n), word];
  else return [at(F64_EDGES, c.draw(F64_EDGES.length - 1)), word];
  if (c.draw(2) === 2n) x = -x;
  return [f64Bits(x), word];
}

export const HASH_SEED = 0xbdd89aa982704029n;

/** A seed for `hash(x, h)`: Julia's `HASH_SEED` (so `hash(x)`), 0, or any word. */
export function genHashSeed(c: Choices): bigint {
  const k = c.draw(2);
  return k < 2n ? at([HASH_SEED, 0n], k) : edgyWord(c);
}

/**
 * A buffer's length for rapidhash: at each of its branches' edges (0-3, 4-7, 8-16, 17-48, past 48 in
 * rounds of 48), or up to a few hundred.
 */
export function genHashLen(c: Choices): bigint {
  if (c.draw(1) !== 0n) return at([0n, 1n, 2n, 3n, 4n, 7n, 8n, 15n, 16n, 17n, 32n, 33n, 48n, 49n, 96n, 97n, 144n, 145n], c.draw(17));
  return c.draw(300);
}

/** A code point's UTF-8 bytes, surrogates too (Python's `chr(cp).encode("utf-8", "surrogatepass")`). */
function utf8Pass(cp: number): number[] {
  if (cp < 0x80) return [cp];
  if (cp < 0x800) return [0xc0 | (cp >> 6), 0x80 | (cp & 0x3f)];
  if (cp < 0x10000) return [0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f)];
  return [0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f)];
}

const SYM_CHARS = [..."abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_!"].map((ch) => ch.charCodeAt(0));

/**
 * A symbol's name for `hashsym` (#1609), as the natural whose base-255 digits, lowest first, are its
 * bytes less one (so no byte is NUL, which a `Symbol` can't hold): empty, ASCII, UTF-8 or any bytes, at
 * MurmurHash3's block edges (8, 16 and 32 bytes) or up to a hundred.
 */
export function genSymName(c: Choices): bigint {
  const n = c.draw(1) !== 0n ? at([0n, 1n, 2n, 7n, 8n, 9n, 15n, 16n, 17n, 23n, 24n, 25n, 31n, 32n, 33n, 48n, 64n, 65n], c.draw(17)) : c.draw(100);
  const kind = c.draw(2);
  const bs: number[] = [];
  while (BigInt(bs.length) < n) {
    if (kind === 0n) bs.push(at(SYM_CHARS, c.draw(63)));
    else if (kind === 1n) {
      const a = c.draw(0x7e) + 1n;
      const b = 0x80n + c.draw(0x77f);
      const d = 0x800n + c.draw(0xd000);
      const e = 0x10000n + c.draw(0xfffff);
      bs.push(...utf8Pass(Number(at([a, b, d, e], c.draw(3)))));
    } else bs.push(Number(c.draw(254) + 1n));
  }
  return bs.reduce((sum, b, i) => sum + BigInt(b - 1) * 255n ** BigInt(i), 0n);
}

/**
 * A power of two for `decompose`: where `hash(::Real)` changes path (0, 63, 64, -1074, 1024 - 53, ...),
 * small, or up to a few thousand either way.
 */
export function genHashPow(c: Choices): bigint {
  const k = c.draw(2);
  if (k === 0n) return at([0n, 1n, -1n, 52n, 53n, 63n, 64n, 65n, -1022n, -1023n, -1074n, -1075n, -1076n, 970n, 971n, 972n, 1023n, 1024n], c.draw(17));
  if (k === 1n) return c.draw(140) - 70n;
  return c.draw(4000) - 2000n;
}

/** A denominator for `decompose`: ±1 (often, as a float's is), 0, a power of two, or any signed integer. */
export function genHashDen(c: Choices): bigint {
  const k = c.draw(3);
  const sign = c.draw(1) !== 0n ? -1n : 1n;
  if (k === 0n) return sign;
  if (k === 1n) return at([0n, 2n, 3n, 4n, 6n, 1n << 64n, 3n << 70n], c.draw(6)) * sign;
  if (k === 2n) return sign << c.draw(130);
  return genInt(c);
}

/**
 * A tuple's length for `hashtup`, `hashset` and `hashdict` (#2040): empty, short, around 32 (where
 * Julia's tuple hash loops, tuple.jl:609), or up to 40.
 */
export function genTupleLen(c: Choices): bigint {
  if (c.draw(1) !== 0n) return at([0n, 1n, 2n, 3n, 31n, 32n, 33n, 40n], c.draw(7));
  return c.draw(40);
}

/** Forty words, the lowest first, each an edge value about half the time (so keys repeat). */
export function genLimbs(c: Choices): bigint {
  let sum = 0n;
  for (let k = 0n; k < 40n; k++) sum += edgyWord(c) << (64n * k);
  return sum;
}

/**
 * A `Char`'s word for `hashchar`: a valid UTF-8 encoding, left-aligned as Julia lays it out, or any
 * 32 bits (an invalid one).
 */
export function genCharWord(c: Choices): bigint {
  if (c.draw(1) !== 0n) return c.draw((1n << 32n) - 1n);
  const a = c.draw(0x7f);
  const b = 0x80n + c.draw(0x77f);
  const d = 0x800n + c.draw(0xd000);
  const e = 0x10000n + c.draw(0xfffff);
  const bs = utf8Pass(Number(at([a, b, d, e], c.draw(3))));
  while (bs.length < 4) bs.push(0);
  return bs.reduce((w, x) => (w << 8n) | BigInt(x), 0n);
}

/** `dict`'s key type (#2042): 0 for `Int64`, 1 for `String`. */
export function genDictKind(c: Choices): bigint {
  return c.draw(1);
}

/** How many operations `dict` runs: none, a few, past the first growths (11 and 43 keys), or up to 240. */
export function genDictLen(c: Choices): bigint {
  if (c.draw(1) !== 0n) return at([0n, 1n, 2n, 10n, 11n, 12n, 43n, 44n, 100n, 240n], c.draw(9));
  return c.draw(240);
}

/** 240 words, each naming one of `dict`'s operations by its low byte (see base.jl's `dict_run`). */
export function genDictOps(c: Choices): bigint {
  let sum = 0n;
  for (let k = 0n; k < 240n; k++) sum += c.draw((1n << 64n) - 1n) << (64n * k);
  return sum;
}

/** base's own generators; `f64bits`, `intnear` and `f64print`, which eval's use too, are `common.ts`'s. */
export const GENERATORS: Record<string, Generator | OperandsGenerator> = {
  f64round: genF64Round,
  dkind: genDictKind,
  dlen: genDictLen,
  dops: genDictOps,
  f64narrow: genF64Narrow,
  f64fma: genF64Fma,
  powargs: genPowOperands,
  shiftcount: genShiftCount,
  fixkind: genFixKind,
  fixword: genFixWord,
  fixcount: genFixCount,
  f64whole: genF64Whole,
  hseed: genHashSeed,
  hlen: genHashLen,
  hpow: genHashPow,
  hden: genHashDen,
  symname: genSymName,
  tuplen: genTupleLen,
  limbs: genLimbs,
  charword: genCharWord,
  intkind: genIntKind,
};

export const CRATE: Crate = {
  driver: `//${cratePath("base")}/driver:base_driver_unproved`,
  binary: `bazel-bin/${cratePath("base")}/driver/base_driver_unproved`,
  ops: {
    fshort: ["f64bits", "word"],
    printi: ["intnear", "word"],
    printf: ["f64print", "word"],
    printb: ["word", "word"],
    printn: ["word", "word"],
    frem: ["f64print", "f64print"],
    frint: ["f64round", "word"],
    fsqrt: ["f64any", "word"],
    fabs: ["f64any", "word"],
    fceil: ["f64round", "word"],
    ffloor: ["f64round", "word"],
    ftrunc: ["f64round", "word"],
    fcopysign: ["f64any", "f64any"],
    fptosi: ["f64whole", "word"],
    fptrunc: ["f64narrow", "word"],
    toword: ["f64any", "word"],
    ofword: ["word", "word"],
    ffma: ["f64fma", "f64fma", "f64fma"],
    fmuladd: ["f64fma", "f64fma", "f64fma"],
    ftwomul: ["f64fma", "f64fma"],
    havefma: ["word", "word"],
    fround: ["f64print", "word"],
    iltf: ["intnear", "f64whole"],
    flti: ["f64whole", "intnear"],
    ieqf: ["intnear", "f64whole"],
    feq: ["f64bits", "f64bits"],
    flt: ["f64bits", "f64bits"],
    fle: ["f64bits", "f64bits"],
    itof: ["word", "word"],
    ftoi: ["f64whole", "word"],
    fadd: ["f64bits", "f64bits"],
    fsub: ["f64bits", "f64bits"],
    fmul: ["f64bits", "f64bits"],
    fdiv: ["f64bits", "f64bits"],
    fneg: ["f64bits", "f64bits"],
    fpow: ["powargs"],
    iadd: ["word", "word"],
    isub: ["word", "word"],
    imul: ["word", "word"],
    ineg: ["word", "word"],
    inot: ["word", "word"],
    iand: ["word", "word"],
    ior: ["word", "word"],
    ixor: ["word", "word"],
    idiv: ["word", "word"],
    irem: ["word", "word"],
    imod: ["word", "word"],
    ifld: ["word", "word"],
    icld: ["word", "word"],
    ipow: ["word", "shiftcount"],
    bpow: ["word", "shiftcount"],
    powmsg: ["word", "shiftcount"],
    ilt: ["word", "word"],
    hashu: ["word", "hseed"],
    hashi: ["intnear", "hseed"],
    hashb: ["word", "hseed"],
    hashint: ["int", "hseed"],
    hashbytes: ["hlen", "nat", "hseed"],
    hashf: ["f64whole", "hseed"],
    decf: ["f64bits", "word"],
    hashdec: ["f64whole", "hseed"],
    hashrat: ["int", "nat", "hseed"],
    hashreal: ["int", "hpow", "hden", "hseed"],
    hashbf: ["int", "hpow", "hseed"],
    hashsym: ["symname", "hseed"],
    hashchar: ["charword", "hseed"],
    hashstr: ["hlen", "nat", "hseed"],
    hashtup: ["tuplen", "limbs", "hseed"],
    hashpair: ["intnear", "f64bits", "hseed"],
    hashset: ["tuplen", "limbs", "hseed"],
    hashdict: ["tuplen", "limbs", "hseed"],
    dict: ["dkind", "dlen", "dops"],
    ishl: ["word", "shiftcount"],
    isshr: ["word", "shiftcount"],
    iushr: ["word", "shiftcount"],
    xadd: ["fixkind", "fixword", "fixword", "fixcount"],
    xsub: ["fixkind", "fixword", "fixword", "fixcount"],
    xmul: ["fixkind", "fixword", "fixword", "fixcount"],
    xneg: ["fixkind", "fixword", "fixword", "fixcount"],
    xand: ["fixkind", "fixword", "fixword", "fixcount"],
    xor: ["fixkind", "fixword", "fixword", "fixcount"],
    xxor: ["fixkind", "fixword", "fixword", "fixcount"],
    xnot: ["fixkind", "fixword", "fixword", "fixcount"],
    xdiv: ["fixkind", "fixword", "fixword", "fixcount"],
    xrem: ["fixkind", "fixword", "fixword", "fixcount"],
    xmod: ["fixkind", "fixword", "fixword", "fixcount"],
    xfld: ["fixkind", "fixword", "fixword", "fixcount"],
    xcld: ["fixkind", "fixword", "fixword", "fixcount"],
    xlt: ["fixkind", "fixword", "fixword", "fixcount"],
    xeq: ["fixkind", "fixword", "fixword", "fixcount"],
    xshl: ["fixkind", "fixword", "fixword", "fixcount"],
    xshr: ["fixkind", "fixword", "fixword", "fixcount"],
    xushr: ["fixkind", "fixword", "fixword", "fixcount"],
    xprint: ["fixkind", "fixword", "fixword", "fixcount"],
    xshow: ["fixkind", "fixword", "fixword", "fixcount"],
    xconv: ["fixkind", "fixkind", "fixword"],
    xwrap: ["fixkind", "fixkind", "fixword"],
    yadd: ["intkind", "fixword", "intkind", "fixword"],
    ysub: ["intkind", "fixword", "intkind", "fixword"],
    ymul: ["intkind", "fixword", "intkind", "fixword"],
    yand: ["intkind", "fixword", "intkind", "fixword"],
    yor: ["intkind", "fixword", "intkind", "fixword"],
    yxor: ["intkind", "fixword", "intkind", "fixword"],
    ydiv: ["intkind", "fixword", "intkind", "fixword"],
    yrem: ["intkind", "fixword", "intkind", "fixword"],
    yfld: ["intkind", "fixword", "intkind", "fixword"],
    ycld: ["intkind", "fixword", "intkind", "fixword"],
    ymod: ["intkind", "fixword", "intkind", "fixword"],
    ylt: ["intkind", "fixword", "intkind", "fixword"],
    yeq: ["intkind", "fixword", "intkind", "fixword"],
    yshl: ["intkind", "fixword", "intkind", "fixword"],
    yshr: ["intkind", "fixword", "intkind", "fixword"],
    yushr: ["intkind", "fixword", "intkind", "fixword"],
  },
};
