// Tests of tools/typescript/lib/pyrandom.ts: the numbers CPython 3's random.Random draws for the same seeds.
import { expect, test } from "bun:test";
import { PyRandom } from "../lib/pyrandom.ts";

test("randint draws as Python's Random(1) does", () => {
  const r = new PyRandom(1);
  expect([5, 0, 9, 14, 100, 1, 3, 1000000, 2 ** 31, 2 ** 32 - 1].map((t) => r.randint(0, t))).toEqual([
    1, 0, 4, 1, 63, 1, 3, 683244, 1630434966, 3387541014,
  ]);
});

test("seeds of 0 and of more than 32 bits", () => {
  const zero = new PyRandom(0);
  expect(Array.from({ length: 8 }, () => zero.randint(0, 9))).toEqual([6, 6, 0, 4, 8, 7, 6, 4]);
  const big = new PyRandom(2n ** 40n + 5n);
  expect(Array.from({ length: 8 }, () => big.randint(0, 9))).toEqual([8, 8, 4, 0, 8, 0, 2, 1]);
});

test("getrandbits and random", () => {
  const r = new PyRandom(7);
  expect(r.getrandbits(32)).toBe(1390851128n);
  expect(r.random()).toBe(0.9478653606090632);
});

test("randintBig draws as Python's randint does at any size", () => {
  // Python: r = random.Random(7); [r.randint(0, t) for t in [0, 1, 2**64 - 1, 2**64 - 1, 10**30, 2**200, 5]]
  const r = new PyRandom(7);
  const tops = [0n, 1n, (1n << 64n) - 1n, (1n << 64n) - 1n, 10n ** 30n, 1n << 200n, 5n];
  expect(tops.map((t) => r.randintBig(0n, t))).toEqual([
    0n, 0n, 12007621696699967246n, 691672907343361484n, 243219004536618414012314642266n,
    399006819711802072375996511403812424709698380176738991273945n, 1n,
  ]);
});
