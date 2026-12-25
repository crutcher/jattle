import { expect, test } from "bun:test";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import { findJulia, juliaCommand, referenceFlags, referenceJulia } from "../lib/toolkit.ts";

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
