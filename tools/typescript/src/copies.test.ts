// Tests of tools/typescript/src/copies.ts (#1114).
import { expect, test } from "bun:test";
import { body, differs } from "./copies.ts";

const source = "//! The helpers.\n\nuse types::{a, b};\nuse types::normal::{\n    c,\n};\n\npub fn f() {}\n";
const copy = "//! A copy.\n//! copy-of: x.rt\n\nuse super::{a, b};\n\npub fn f() {}\n";

test("the header (comments, blank lines, use lines that run on) is left out", () => {
  expect(body(source)).toEqual(["pub fn f() {}", ""]);
  expect(body(copy)).toEqual(["pub fn f() {}", ""]);
});

test("a copy whose headers differ is in step; one whose body differs isn't", () => {
  expect(differs(copy, source)).toBeNull();
  expect(differs(copy.replace("f()", "g()"), source)).toContain("line 1 differs");
  expect(differs(copy + "fn more() {}\n", source)).toContain("line 2 differs");
});
