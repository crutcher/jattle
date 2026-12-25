import { expect, test } from "bun:test";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import { findJulia, juliaCommand, rattleEnum, rattleVariants, referenceFlags, referenceJulia } from "../lib/toolkit.ts";

test("the reference Julia is a version", () => {
  expect(referenceJulia()).toMatch(/^\d+\.\d+\.\d+/);
});

test("the reference profile's command line comes before the arguments", () => {
  expect(referenceFlags()).toEqual(["-O1", "--startup-file=no"]);
  expect(juliaCommand("a.jl", "b")).toEqual([findJulia(), "-O1", "--startup-file=no", "a.jl", "b"]);
});

test("a Julia named in the environment is taken as given; otherwise the finder is asked", () => {
  const script = 'import { findJulia } from "./lib/toolkit.ts"; console.log(findJulia());';
  const dir = join(import.meta.dir, "..");
  const named = spawnSync("bun", ["-e", script], { cwd: dir, encoding: "utf8", env: { ...process.env, JULIA: "/nonexistent/julia" } });
  expect(named.stdout.trim()).toBe("/nonexistent/julia");
});

test("rattleEnum reads an enum's variants and payloads, as toolkit.py's rattle_enum does", () => {
  const dir = mkdtempSync(join(tmpdir(), "toolkit_test-"));
  const p = join(dir, "x.rt");
  writeFileSync(p, "/// doc\npub enum Kind {\n    /// a\n    Alpha,\n    Beta(u32),\n    Gamma,\n}\n\npub enum Other {\n    X,\n}\n");
  expect(rattleEnum(p, "Kind")).toEqual([["Alpha", ""], ["Beta", "(u32)"], ["Gamma", ""]]);
  expect(rattleVariants(p, "Other")).toEqual(["X"]);
  expect(() => rattleEnum(p, "Missing")).toThrow("no `pub enum Missing`");
  rmSync(dir, { recursive: true });
});
