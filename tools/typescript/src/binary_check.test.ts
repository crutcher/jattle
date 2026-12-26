// Tests of tools/typescript/src/binary_check.ts (#1890): how it reads the expectations. The check itself
// was compared with tools/python/binary_check.py on full runs, byte for byte (#1890's PR); presubmit runs
// it on the built binary.
import { expect, test } from "bun:test";
import { mkdtempSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ENDLESS, expectedRun, knownDifferences, named, PASSES } from "./binary_check.ts";

const latin1 = (s: string) => Buffer.from(s, "utf8").toString("latin1");

test("a .out file's status line, warnings and output", () => {
  const dir = mkdtempSync(join(tmpdir(), "binary_check_test-"));
  try {
    const out = join(dir, "p.out");
    writeFileSync(out, "ok\n┌ Warning: w\n└ @ FILE:1\nhello\n");
    expect(expectedRun(out)).toEqual(["ok", [latin1("┌ Warning: w"), latin1("└ @ FILE:1")], "hello\n"]);
    writeFileSync(out, "DomainError\nx\n");
    expect(expectedRun(out)).toEqual(["DomainError", [], "x\n"]);
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("an expectation names the file by its full path, and by ~/FILE on location lines at home", () => {
  const dir = mkdtempSync(join(tmpdir(), "binary_check_test-"));
  try {
    const full = join(realpathSync(dir), "FILE");
    const text = latin1("in FILE\n   @ Main FILE:2\n└ @ FILE:3\n");
    expect(named(text, dir)).toBe(latin1(`in ${full}\n   @ Main ${full}:2\n└ @ ${full}:3\n`));
    expect(named(text, dir, true)).toBe(latin1(`in ${full}\n   @ Main ~/FILE:2\n└ @ ~/FILE:3\n`));
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("known differences: one program a line, comments and blank lines left out", () => {
  const dir = mkdtempSync(join(tmpdir(), "binary_check_test-"));
  try {
    writeFileSync(join(dir, "known_differences.txt"), "# why\ntests/conformance/run/a.jl  # #12\n\n  b.jl\n");
    expect(knownDifferences(dir)).toEqual(new Set(["tests/conformance/run/a.jl", "b.jl"]));
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test("both passes: the default evaluator and the machine", () => {
  expect(PASSES).toEqual([
    [[], ""],
    [["--machine"], " [--machine]"],
  ]);
});

test("programs that never end are checked by both evaluators, each for the lines it prints first (#921)", () => {
  expect(ENDLESS.map(([name, , lines, ways]) => [name, lines, ways])).toEqual([
    ["a loop after a print", 1, [[], ["--machine"]]],
    ["a loop that prints", 40000, [[], ["--machine"]]],
  ]);
  for (const [, text] of ENDLESS) expect(text).toContain("while true");
});
