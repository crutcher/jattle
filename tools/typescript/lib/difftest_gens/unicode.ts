/**
 * unicode's difftest generators and operations (#1972; ported from `tools/python/difftest_gens/unicode.py`):
 * what only unicode's operations reach, then `GENERATORS` and `CRATE`, one entry a line.
 */
import { at, type Choices, type Generator } from "./common.ts";
import type { Crate } from "./index.ts";

/**
 * A code point of a `Char` that isn't malformed, 0 to 0x1fffff (#1452): ASCII, Latin-1, the BMP, the
 * planes above it, an edge (the surrogates, the last code point and past it), or above 0x1fffff, an
 * error to both sides. unicode_check.sh checks every one; this is for regressions and a quick look.
 */
export function genCodepoint(c: Choices): bigint {
  const k = c.draw(6);
  if (k === 0n) return c.draw(0x7f);
  if (k === 1n) return 0x80n + c.draw(0x7f);
  if (k === 2n) return c.draw(0xffff);
  if (k === 3n) return 0x10000n + c.draw(0xfffff);
  if (k === 4n) return at([0xd7ffn, 0xd800n, 0xdfffn, 0xe000n, 0xfffdn, 0xffffn, 0x10ffffn, 0x110000n, 0x1fffffn], c.draw(8));
  if (k === 5n) return c.draw(0x1fffff);
  return 0x200000n + c.draw(0xff);
}

export const GENERATORS: Record<string, Generator> = {
  codepoint: genCodepoint,
};

export const CRATE: Crate = {
  driver: "//tests/drivers/unicode:unicode_driver",
  binary: "bazel-bin/tests/drivers/unicode/unicode_driver",
  ops: Object.fromEntries(
    ["isprint", "category", "isspace", "isletter", "isnumeric", "ispunct", "isassigned", "textwidth",
      "uppercase", "lowercase", "titlecase", "uppershift", "lowershift", "titleshift", "isuppercase", "islowercase"].map((name) => [name, ["codepoint"]]),
  ),
};
