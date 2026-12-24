// Tests of tools/typescript/src/crate_tests.ts (#1189).
import { expect, test } from "bun:test";
import { hasOwnTests, isTestPackage, testedBy } from "./crate_tests.ts";

test("test packages are tests themselves", () => {
  expect(isTestPackage("crates/math/nat/laws")).toBe(true);
  expect(isTestPackage("crates/rattle/check/tests")).toBe(true);
  expect(isTestPackage("tests/conformance/run_check")).toBe(true);
  expect(isTestPackage("tests/drivers/nat")).toBe(false);
});

test("own tests need both a rattle_test target and a #[test]", () => {
  expect(hasOwnTests('rattle_test(name = "x_test")', "#[test]\nfn t() {}")).toBe(true);
  expect(hasOwnTests('rattle_library(name = "x")', "#[test]\nfn t() {}")).toBe(false);
  expect(hasOwnTests('rattle_test(name = "x_test")', "fn f() {}")).toBe(false);
});

test("a dedicated package or a home counts", () => {
  const pkgs = new Set(["crates/math/nat", "crates/math/nat/laws", "crates/verne/syntax", "crates/verne/syntax/matchers", "crates/util/utf8"]);
  expect(testedBy({ pkg: "crates/math/nat", build: "", src: "" }, pkgs)).toBe("crates/math/nat/laws");
  expect(testedBy({ pkg: "crates/verne/syntax", build: "", src: "" }, pkgs)).toBe("crates/verne/syntax/matchers");
  expect(testedBy({ pkg: "crates/util/utf8", build: "", src: "" }, pkgs)).toBeNull();
});
