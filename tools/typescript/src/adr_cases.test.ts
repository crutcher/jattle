// Tests of tools/typescript/src/adr_cases.ts: tools/python/adr_cases_test.py's cases, ported (#829), and
// a seeded failure of each rule.
import { expect, test } from "bun:test";
import { cpSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { type Case, cases, check, cited, table } from "./adr_cases.ts";

test("citations", () => {
  expect(cited("ADR 0001 case 0004", "0004", "x.md")).toBe(true);
  expect(cited("cases 0002 and 0003", "0003", "x.md")).toBe(true);
  expect(cited("cases 0004, 0005 and 0006", "0005", "x.md")).toBe(true);
  expect(cited("see [it](../adr/x.md)", "0007", "x.md")).toBe(true);
  expect(cited("case 00041", "0004", "x.md")).toBe(false);
  expect(cited("case 0005", "0004", "x.md")).toBe(false);
});

test("a word boundary knows Unicode letters, as Python's does", () => {
  expect(cited("écase 0004", "0004", "x.md")).toBe(false);
  expect(cited("case 0004é", "0004", "x.md")).toBe(false);
  expect(cited("(case 0004)", "0004", "x.md")).toBe(true);
});

test("the repository agrees", () => {
  expect(check()).toEqual([]);
});

test("each rule's seeded failure is found", () => {
  const root = mkdtempSync(join(tmpdir(), "adr_cases-"));
  try {
    const all: Case[] = [
      { n: "0001", file: "0001-a.md", issue: 1, what: "A", places: ["cites.md", "silent.md", "missing.md"] },
      { n: "0002", file: "0002-b.md", issue: 2, what: "B", places: [] },
    ];
    mkdirSync(join(root, "variants"));
    writeFileSync(join(root, "variants", "0001-a.md"), "");
    writeFileSync(join(root, "variants", "0003-c.md"), "");
    writeFileSync(join(root, "variants", "README.md"), "no table");
    writeFileSync(join(root, "cites.md"), "case 0001");
    writeFileSync(join(root, "silent.md"), "nothing");
    expect(check(all, root)).toEqual([
      "case 0001: silent.md doesn't cite it (`case 0001`)",
      "case 0001: missing.md doesn't exist",
      "case 0002: no write-up variants/0002-b.md",
      "variants/README.md: its table of cases isn't tools/typescript/src/adr_cases.ts's (`--table` prints it)",
      "0003-c.md: a write-up that tools/typescript/src/adr_cases.ts doesn't list",
    ]);
    writeFileSync(join(root, "variants", "README.md"), `# x\n\n${table(all)}\n`);
    writeFileSync(join(root, "variants", "0002-b.md"), "");
    rmSync(join(root, "variants", "0003-c.md"));
    cpSync(join(root, "cites.md"), join(root, "silent.md"));
    writeFileSync(join(root, "missing.md"), "see 0001-a.md");
    expect(check(all, root)).toEqual([]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("cases 0007 and 0008 are listed, each cited in the top-level README's list of Julia's bugs (#2012)", () => {
  const byNumber = new Map(cases().map((c) => [c.n, c]));
  expect([byNumber.get("0007")?.issue, byNumber.get("0008")?.issue]).toEqual([537, 189]);
  for (const n of ["0007", "0008"]) expect(byNumber.get(n)?.places).toContain("README.md");
});
