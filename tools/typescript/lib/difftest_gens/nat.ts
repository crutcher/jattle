/**
 * nat's difftest generators and operations (#1971; ported from `tools/python/difftest_gens/nat.py`): what
 * only nat's operations reach, then `GENERATORS` and `CRATE`, one entry a line. What other crates use
 * too is in `common.ts`.
 */
import { type Choices, genNat, genText, type Generator } from "./common.ts";
import type { Crate } from "./index.ts";

/** A numerator for a ratio's float: any natural, or a small one shifted (ties, exact values). */
export function genRatioNum(c: Choices): bigint {
  if (c.draw(2) === 0n) return (2n * c.draw(1 << 20) + 1n) << c.draw(60);
  return genNat(c);
}

/** A denominator for a ratio's float, never 0: a power of ten (a decimal literal), a power of two deep enough for subnormals and below, or any natural. */
export function genRatioDen(c: Choices): bigint {
  const k = c.draw(3);
  if (k === 0n) return 10n ** c.draw(400);
  if (k === 1n) return 2n ** c.draw(1200);
  return genNat(c) || 1n;
}

export const genMode: Generator = (c) => c.draw(3);

export const GENERATORS: Record<string, Generator> = {
  text: genText,
  mode: genMode,
  rationum: genRatioNum,
  ratioden: genRatioDen,
};

export const CRATE: Crate = {
  driver: "//tests/drivers/nat:nat_driver_unproved",
  binary: "bazel-bin/tests/drivers/nat/nat_driver_unproved",
  ops: {
    add: ["nat", "nat"],
    sub: ["nat", "nat"],
    mul: ["nat", "nat"],
    mulsmall: ["nat", "word", "word"],
    lt: ["nat", "nat"],
    eq: ["nat", "nat"],
    and: ["nat", "nat"],
    or: ["nat", "nat"],
    xor: ["nat", "nat"],
    andnot: ["nat", "nat"],
    bitlen: ["nat"],
    tz: ["nat"],
    popcount: ["nat"],
    isqrt: ["nat"],
    testbit: ["nat", "shift"],
    shl: ["nat", "shift"],
    lowbits: ["nat", "shift"],
    setbit: ["nat", "shift"],
    shr: ["nat", "shift"],
    round: ["nat", "precision", "mode"],
    todigits: ["nat", "base"],
    fromdigits: ["nat", "word"],
    fromtext: ["text", "base"],
    tof64: ["nat"],
    ratiof64: ["rationum", "ratioden"],
    pow: ["nat", "exponent"],
    gcd: ["nat", "nat"],
    div: ["nat", "nat"],
    rem: ["nat", "nat"],
    divsmall: ["nat", "word"],
    remsmall: ["nat", "word"],
  },
  // Operations whose second operand is worth making equal to the first now and then.
  same: ["sub", "lt", "eq", "and", "or", "xor", "andnot", "div", "rem", "gcd"],
};
