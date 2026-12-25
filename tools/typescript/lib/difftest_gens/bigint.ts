/**
 * bigint's difftest generators and operations (#1976; ported from `tools/python/difftest_gens/bigint.py`):
 * what only bigint's operations reach, then `GENERATORS` and `CRATE`, one entry a line. What other crates
 * use too is in `common.ts`.
 */
import { at, bytesInt, type Choices, type Generator, genText, intBytes } from "./common.ts";
import type { Crate } from "./index.ts";

/** Digits as `genText` makes them, after no sign, `-` or `+`: the text as a number whose bytes it is. */
export function genSignedText(c: Choices): bigint {
  const sign = at([[], [0x2d], [0x2b]], c.draw(2));
  const digits = genText(c);
  return bytesInt([...sign, ...intBytes(digits)]);
}

export const GENERATORS: Record<string, Generator> = {
  signedtext: genSignedText,
};

export const CRATE: Crate = {
  driver: "//tests/drivers/bigint:bigint_driver_unproved",
  binary: "bazel-bin/tests/drivers/bigint/bigint_driver_unproved",
  ops: {
    add: ["int", "int"],
    sub: ["int", "int"],
    mul: ["int", "int"],
    neg: ["int"],
    div: ["int", "int"],
    rem: ["int", "int"],
    fld: ["int", "int"],
    mod: ["int", "int"],
    cld: ["int", "int"],
    pow: ["int", "exponent"],
    gcd: ["int", "int"],
    and: ["int", "int"],
    or: ["int", "int"],
    xor: ["int", "int"],
    not: ["int"],
    totext: ["int", "base"],
    tof64: ["int"],
    truncf64: ["word"],
    floorf64: ["word"],
    ceilf64: ["word"],
    exactf64: ["word"],
    roundf64: ["word"],
    fromtext: ["signedtext", "base"],
    toi64: ["int"],
    tou64: ["int"],
    toi128: ["int"],
    tou128: ["int"],
    shl: ["int", "shift"],
    shr: ["int", "shift"],
    lt: ["int", "int"],
    eq: ["int", "int"],
  },
  // Operations whose second operand is worth making equal to the first now and then.
  same: ["sub", "lt", "eq", "add", "div", "rem", "fld", "mod", "cld", "gcd", "and", "or", "xor"],
};
