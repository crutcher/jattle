// Tests of tools/typescript/src/ladder_passes.ts (#1021): each case a mistake the scratch passes made.
import { expect, test } from "bun:test";
import {
  bound, checks, dropPanicMarks, dropPartialMarks, fnAt, fnSpan, goalLines, inStringAfter, literalLines, lonePartials,
  named, splitBody, splitText, statements, strictMapped, toStrict, unsafeRewrite,
} from "./ladder_passes.ts";

test("a literal open across lines is tracked, and a char literal isn't a quote", () => {
  expect(inStringAfter('let s = b"one', false)).toBe(true);
  expect(inStringAfter('two";', true)).toBe(false);
  expect(inStringAfter("let c = '\"';", false)).toBe(false);
  expect(literalLines('a(b"x\n  y\n  z");\nb();')).toEqual(["  y", '  z");']);
});

test("a rewrite that re-indents a literal's line, or loses or doubles a check, is unsafe", () => {
  const before = 'expect_that_pure!(log, f(), eq(b"a\n  b"));\nverify_true_pure!(x)?;';
  expect(unsafeRewrite(before, before)).toBeNull();
  expect(unsafeRewrite(before, before.replace("\n  b", "\n      b"))).toContain("literal");
  expect(unsafeRewrite(before, before + "\nverify_true_pure!(x)?;")).toContain("appears 2 times");
  expect(unsafeRewrite(before, 'expect_that_pure!(log, f(), eq(b"a\n  b"));')).toContain("appears 0 times");
  expect(checks("prove_that!(x, m);\nlog.expect(c, b\"m\");").size).toBe(2);
});

test("fnSpan takes a function with its attributes; fnAt names the function at a line", () => {
  const lines = ["/// doc", "#[test]", "#[partial]", "fn t() -> u8", "    always io { ⊤ }", "{", "    1", "}", "fn u() {}"];
  expect(fnSpan(lines, "t")).toEqual([0, 3, 7]);
  expect(fnAt(lines, 7)).toBe("t");
});

test("named takes functions with goals, and the function at a compile error's location", () => {
  const out = "error: `tests-run_it-closure-2-FnOnce-call_once` has goals\nerror: `lower_tests-x` has goals\n";
  expect([...named(out)].sort()).toEqual(["run_it", "x"]);
});

test("goalLines attributes each goal to the file of its error, not by line alone", () => {
  const out = "error: `a` has goals\n  --> crates/x/src/one.rt:10:1\n    goal g, line 12 : …\nerror: `b` has goals\n  --> crates/x/src/two.rt:3:1\n    goal h, line 12 : …";
  const g = goalLines(out);
  expect([...(g.get("crates/x/src/one.rt") ?? [])]).toEqual([12]);
  expect([...(g.get("crates/x/src/two.rt") ?? [])]).toEqual([12]);
});

test("dropPanicMarks only touches test files", () => {
  const t = "fn t()\n    panics_only_if { ⊤ }\n{\n}";
  expect(dropPanicMarks(t, "crates/x/src/tests.rt")).toBe("fn t()\n{\n}");
  expect(dropPanicMarks(t, "crates/x/src/lib.rt")).toBe(t);
});

test("dropPartialMarks leaves tests, recursive helpers, trait methods and printers marked", () => {
  const t = [
    "#[partial]", "fn helper() -> u8 {", "    1", "}",
    "#[partial]", "fn rec(n: u8) -> u8 {", "    rec(n)", "}",
    "#[partial]", "fn holds(&self) -> bool {", "    true", "}",
    "#[partial]", "fn talks()", "    always io { ⊤ }", "{", "}",
    "#[test]", "#[partial]", "fn t() -> u8 {", "    0", "}",
  ].join("\n");
  const out = dropPartialMarks(t, "crates/x/src/tests.rt");
  expect(out.split("\n").filter((l) => l === "#[partial]").length).toBe(4);
  expect(out).toContain("fn helper() -> u8 {");
  expect(out.split("fn helper")[0]?.trimEnd().endsWith("#[partial]")).toBe(false);
});

test("toStrict makes a partial body strict", () => {
  expect(toStrict("    Env::new().check_partial(|log: &mut Log, _rng: &mut Rng| -> Result<(), Failure> {"))
    .toBe("    Env::new().check(|log: &mut Log, _rng: &mut Rng| -> Result<(), Failure>\n        total_if { ⊤ }\n    {");
});

test("statements and bound: a let pattern binds each of its names", () => {
  expect(statements(["let a = 1;", "if a {", "  b();", "}", "c();"])).toEqual([[0], [1, 2, 3], [4]]);
  expect(bound("let (w, mut x) = f();")).toEqual(["w", "x"]);
  expect(bound("let Some(y) = g() else { return Ok(()) };")).toEqual(["y"]);
});

test("splitBody taints a variable a faulted statement changes in place", () => {
  const body = ["let mut s = Vec::new();", "s.push(slow());", "verify_true_pure!(s.len() == 1)?;", "verify_true_pure!(1 == 1)?;", "Ok(())"];
  const r = splitBody(body, (j) => j === 1);
  expect(r?.strict).toEqual(["verify_true_pure!(1 == 1)?;"]);
  expect(r?.partial).toEqual(["let mut s = Vec::new();", "s.push(slow());", "verify_true_pure!(s.len() == 1)?;"]);
});

test("splitBody gives nothing when no untainted check is left", () => {
  expect(splitBody(["let x = slow();", "verify_true_pure!(x == 1)?;", "Ok(())"], (j) => j === 0)).toBeNull();
});

test("strictMapped maps each output line to its original, and splitText splits by faulted original lines", () => {
  const t = [
    "    Env::new().check_partial(|log: &mut Log, _rng: &mut Rng| -> Result<(), Failure> {",
    "        verify_true_pure!(fast())?;",
    "        verify_true_pure!(slow())?;",
    "        Ok(())",
    "    }).finish()",
  ].join("\n");
  expect(lonePartials(t.split("\n"))).toEqual([[0, 4]]);
  const s = strictMapped(t);
  expect(s.from.slice(0, 5)).toEqual([0, null, null, 1, 2]);
  const r = splitText(t, new Set([2]));
  expect(r.split).toBe(1);
  expect(r.text).toContain(".and(Env::new().check_partial(");
  expect(unsafeRewrite(t, r.text)).toBeNull();
});

test("a rewrite that drops a check of any rung is unsafe, _why and _io included", () => {
  const before = "verify_that_why!(why, x, eq(1)) && verify_that_why!(why, y, eq(2))\nexpect_that_io!(&mut r, z, eq(3));";
  expect(unsafeRewrite(before, "verify_that_why!(why, x, eq(1))\nexpect_that_io!(&mut r, z, eq(3));")).toContain("appears 0 times");
  expect(unsafeRewrite(before, "verify_that_why!(why, x, eq(1)) && verify_that_why!(why, y, eq(2))")).toContain("appears 0 times");
});

