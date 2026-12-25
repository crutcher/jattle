import { expect, test } from "bun:test";
import { JULIA, juliaCommand, referenceFlags, referenceJulia } from "../lib/toolkit.ts";

test("the reference Julia is a version", () => {
  expect(referenceJulia()).toMatch(/^\d+\.\d+\.\d+/);
});

test("the reference profile's command line comes before the arguments", () => {
  expect(referenceFlags()).toEqual(["-O1", "--startup-file=no"]);
  expect(juliaCommand("a.jl", "b")).toEqual([JULIA, "-O1", "--startup-file=no", "a.jl", "b"]);
});
