// Tests of tools/typescript/src/check_names.ts: tools/python/check_names_test.py's cases, ported (#829).
import { expect, test } from "bun:test";
import { problems } from "./check_names.ts";

test("a qualified name passes", () => {
  expect(problems("a.md", "use `verify_that_pure!(x, eq(1))?`")).toEqual([]);
});

test("the prove forms pass", () => {
  expect(problems("a.md", "prove_that!(x, lt(9)); prove_true!(c);")).toEqual([]);
});

test("each bare name is found", () => {
  expect(problems("a.md", "expect_that!(r, x, m)\nok\nassert_that!(x, m)")).toEqual(["a.md:1: expect_that!", "a.md:3: assert_that!"]);
});

test("a line about googletest is exempt", () => {
  expect(problems("a.md", "googletest-rust's `verify_that!`")).toEqual([]);
});

test("a macro path is not a use", () => {
  expect(problems("a.rt", "$crate::expect_that!(x)")).toEqual([]);
});

test("check's bare check_all is an old name; its qualified forms pass", () => {
  expect(problems("a.rt", "check_all!(cfg; A)")).toEqual(["a.rt:1: check_all!"]);
  expect(problems("a.rt", "check_all_pure!(log, cfg; A); check_all_io!(cfg; A)")).toEqual([]);
});

