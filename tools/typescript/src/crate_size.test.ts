// Tests of tools/typescript/src/crate_size.ts and lib/crate_size.ts: tools/python/crate_size_test.py's cases,
// ported (#829), and the order and rows the Python tool printed.
import { expect, test } from "bun:test";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { crates, lines, PARTS } from "../lib/crate_size.ts";
import { lineCount, ROOT } from "../lib/toolkit.ts";
import { bySize, row } from "./crate_size.ts";

const found = new Map(crates().map((c) => [c.pkg, c.target]));
const natPkg = [...found].find(([pkg, target]) => target === "nat" && pkg.startsWith("crates/"))?.[0] ?? "";

test("finds libraries and binaries by package", () => {
  expect(natPkg).not.toBe("");
  expect(found.get("tests/drivers/bigfloat")).toBe("bigfloat_driver_unproved");
  // Two crates are named laws; each is found under its own package.
  expect(found.get(natPkg + "/laws")).toBe("laws");
  const bigint = [...found].find(([pkg, target]) => target === "bigint" && pkg.startsWith("crates/"))?.[0];
  expect(found.get(bigint + "/laws")).toBe("laws");
});

test("counts code, specs, proofs and lemmas", () => {
  let byHand = 0;
  for (const [part, suffix] of Object.entries(PARTS)) {
    const dir = join(ROOT, natPkg, part);
    let names: string[] = [];
    try {
      names = readdirSync(dir, { recursive: true, encoding: "utf8" });
    } catch {}
    for (const p of names.filter((n) => n.endsWith(suffix))) byHand += lineCount(readFileSync(join(dir, p), "utf8"));
  }
  expect(lines(natPkg)).toBe(byHand);
  // The exported lemmas count: they are reproved with the crate.
  expect(lines(natPkg)).toBeGreaterThan(lineCount(readFileSync(join(ROOT, natPkg, "lemmas", "Widths.antt"), "utf8")));
});

test("lines are counted as Python's splitlines counts them", () => {
  expect(lineCount("")).toBe(0);
  expect(lineCount("a")).toBe(1);
  expect(lineCount("a\n")).toBe(1);
  expect(lineCount("a\r\nb\rc\u2028d\n\n")).toBe(5);
});

test("largest first; ties by package part by part, last first", () => {
  const order = bySize([
    { pkg: "crates/a/x", target: "x", lines: 5 },
    { pkg: "crates/a-b/x", target: "x", lines: 5 },
    { pkg: "crates/z", target: "z", lines: 9 },
  ]).map((c) => c.pkg);
  expect(order).toEqual(["crates/z", "crates/a-b/x", "crates/a/x"]);
});

test("a row is padded, and marked past the budget", () => {
  expect(row({ pkg: "crates/math/nat", target: "nat", lines: 3600 }, 10000)).toBe(
    "   3600  nat                  crates/math/nat",
  );
  expect(row({ pkg: "p", target: "t", lines: 11 }, 10)).toBe("     11  t                    p  over the budget");
});
