// Tests of tools/typescript/src/generated.ts: tools/python/generated_test.py's cases, ported (#829), on a
// directory made for them.
import { afterEach, beforeEach, expect, test } from "bun:test";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ROOT } from "../lib/toolkit.ts";
import { checkOne, generators } from "./generated.ts";

let root = "";
const gen = [process.execPath, "gen.ts"];

beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), "generated-"));
  writeFileSync(join(root, "gen.ts"), 'require("node:fs").writeFileSync("out.txt", "made\\n");\n');
});
afterEach(() => rmSync(root, { recursive: true, force: true }));

test("current output", () => {
  writeFileSync(join(root, "out.txt"), "made\n");
  expect(checkOne(gen, ["out.txt"], root)).toEqual({ differ: [], err: null });
});

test("drift is reported and the file kept", () => {
  writeFileSync(join(root, "out.txt"), "edited by hand\n");
  expect(checkOne(gen, ["out.txt"], root).differ).toEqual(["out.txt"]);
  expect(readFileSync(join(root, "out.txt"), "utf8")).toBe("edited by hand\n");
});

test("a new output is removed again", () => {
  expect(checkOne(gen, ["out.txt"], root).differ).toEqual(["out.txt"]);
  expect(existsSync(join(root, "out.txt"))).toBe(false);
});

test("a failing generator gives its last line of error, and the file is kept", () => {
  writeFileSync(join(root, "out.txt"), "kept\n");
  writeFileSync(join(root, "bad.ts"), 'require("node:fs").writeFileSync("out.txt", "x"); console.error("one\\ntwo"); process.exit(3);\n');
  expect(checkOne([process.execPath, "bad.ts"], ["out.txt"], root)).toEqual({ differ: null, err: ["two"] });
  expect(readFileSync(join(root, "out.txt"), "utf8")).toBe("kept\n");
});

test("every listed output exists", () => {
  for (const { gen, outputs } of generators()) {
    expect(existsSync(join(ROOT, gen))).toBe(true);
    for (const o of outputs) expect(existsSync(join(ROOT, o))).toBe(true);
  }
});
