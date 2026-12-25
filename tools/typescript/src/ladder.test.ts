// Tests of tools/typescript/src/ladder.ts (#1021).
import { expect, test } from "bun:test";
import { parseBuild } from "../lib/repo.ts";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { callArgs, countRungs, crateOf, emptyStrict, firstError, fixImports, giveBack, importsInPlace, order, proved, rewrite, unproved, type Crate } from "./ladder.ts";

test("parseBuild reads a crate's name and its deps, without its own package or test deps", () => {
  const c = parseBuild("crates/verne/dispatch", `rattle_library(
    name = "dispatch",
    test_deps = ["//crates/rattle/expect"],
    deps = [
        "//crates/verne/types",
        "//crates/verne/types/testing:types_testing",
        "@rattle//library/std",
    ],
)`);
  expect(c?.name).toBe("dispatch");
  expect(c?.deps).toEqual(["crates/verne/types", "crates/verne/types/testing"]);
});

const C = (pkg: string, deps: string[] = []): Crate => ({ pkg, name: pkg.split("/").pop() ?? "", deps, build: "", files: [] });

test("order puts each crate after what it depends on, and what blocks more first in a layer", () => {
  const all = [C("app", ["mid", "leafb"]), C("mid", ["leafa"]), C("leafa"), C("leafb"), C("lonely")];
  const o = order(all).map((x) => `${x.layer}:${x.crate.pkg}:${x.blocks}`);
  expect(o).toEqual(["0:leafa:2", "0:leafb:1", "0:lonely:0", "1:mid:1", "2:app:0"]);
});

test("crateOf picks the nearest enclosing crate", () => {
  const all = [C("crates/verne/types"), C("crates/verne/types/testing")];
  expect(crateOf("crates/verne/types/testing/src/lib.rt", all)?.pkg).toBe("crates/verne/types/testing");
  expect(crateOf("crates/verne/types/src/lib.rt", all)?.pkg).toBe("crates/verne/types");
});

test("callArgs splits top-level arguments, past brackets, strings and chars", () => {
  const t = `f(a, g(b, c), "x, y", ',', [1, 2]) rest`;
  const r = callArgs(t, 1);
  expect(r?.[0].map((s) => s.trim())).toEqual(["a", "g(b, c)", `"x, y"`, `','`, "[1, 2]"]);
  expect(t.slice(r?.[1])).toBe(" rest");
});

test("proved turns a runner check on its own line into its proved form", () => {
  expect(proved("    expect_that_pure!(log, f(x), eq(3));")).toBe("    prove_that!(f(x), eq(3));");
  expect(proved("  verify_true_pure!(a < b)?;")).toBe("  prove_true!(a < b);");
  expect(proved("  verify_that_pure!(x, lt(9))?;")).toBe("  prove_that!(x, lt(9));");
  expect(proved("  let ok = expect_that_pure!(log, x, eq(1));")).toBeNull();
  expect(proved("  verify_true_pure!(c)?.then();")).toBeNull();
});

test("unproved attributes each goal to the file of its error", () => {
  const out = `error: \`tests-a\` has goals
  --> crates/x/src/one.rt:10:1
    goal prove_true!prove_that-requires, line 12 : …
    goal prove_that!prove_that-2-requires, line 14 : …
error: \`tests-b\` has goals
  --> crates/x/src/two.rt:3:1
    goal prove_true!prove_that-requires, line 12 : …`;
  const u = unproved(out);
  expect([...(u.get("crates/x/src/one.rt") ?? [])]).toEqual([12, 14]);
  expect([...(u.get("crates/x/src/two.rt") ?? [])]).toEqual([12]);
});

test("countRungs counts each rung, and not a qualified name as a bare one", () => {
  const t = "assert!(a); assert_eq!(a, b); expect_that_io!(r, x, m); verify_that_pure!(x, m)?; prove_true!(c); verify_that_why!(w, x, m);";
  expect(countRungs(t)).toEqual([2, 0, 1, 1, 1, 1, 0, 0]);
  expect(countRungs("Env::new().check(|l, r| {}); e.check_partial(|l, r| {}); check_types(Env::new(), |l| {})").slice(6)).toEqual([1, 2]);
});

test("fixImports keeps the matchers and names exactly the checks used", () => {
  const t = `use expect::{eq, Recorder, expect_that_io, prove_that};
fn t() { Env::new().check(|log: &mut Log, _rng: &mut Rng| -> Result<(), Failure> { expect_that_pure!(log, x, eq(1)); Ok(()) }) }`;
  expect(fixImports(t).split("\n")[0]).toBe("use expect::{eq, expect_that_pure, Env, Failure, Log, Rng};");
});

test("emptyStrict finds a strict body with no check, and not one with a check", () => {
  const empty = "Env::new().check(|l: &mut Log, r: &mut Rng| -> Result<(), Failure>\n    total_if { ⊤ }\n    {\n    let x = 1;\n    Ok(())\n})";
  const full = "Env::new().check(|l: &mut Log, r: &mut Rng| -> Result<(), Failure>\n    total_if { ⊤ }\n    {\n    expect_that_pure!(l, 1, eq(1));\n    Ok(())\n})";
  expect(emptyStrict(empty)).toBe(1);
  expect(emptyStrict(full)).toBe(0);
});


// prove-up's rewriting, on a fixture file (#1879).
const FIXTURE = readFileSync(join(import.meta.dir, "testdata/prove_up.rt.txt"), "utf8");

test("rewrite proves each runner check and names the proofs in the import, every line in its place", () => {
  const r = rewrite(FIXTURE);
  const lines = r.text.split("\n");
  expect(lines.length).toBe(FIXTURE.split("\n").length);
  expect(lines[3]).toBe("use expect::{eq, prove_that, prove_true, Env, Failure, Log, Rng};");
  expect(lines[13]).toBe("        prove_that!(is_continuation(0x80), eq(true));");
  expect(lines[14]).toBe("        prove_true!(valid_text(b\"\"));");
  expect([...r.changed.keys()]).toEqual([14, 15]);
});

test("giveBack restores a claim the build couldn't prove, and its runner form's import", () => {
  const r = rewrite(FIXTURE);
  const back = giveBack(r.text, r.changed, [15]);
  const lines = back.text.split("\n");
  expect(back.sent).toBe(1);
  expect(lines[3]).toBe("use expect::{eq, expect_true_pure, prove_that, Env, Failure, Log, Rng};");
  expect(lines[14]).toBe("        expect_true_pure!(log, valid_text(b\"\"));");
  expect([...r.changed.keys()]).toEqual([14]);
  // A line it didn't rewrite isn't given back.
  expect(giveBack(back.text, r.changed, [5]).sent).toBe(0);
});

test("importsInPlace fixes each import for the checks after it, as in a library with a test module", () => {
  const t = [
    "use expect::{eq, note, verify_that_why};",
    "fn law(why: &mut Text) -> bool { verify_that_why!(why, 1, eq(1)) }",
    "mod tests {",
    "    use expect::{eq, expect_that_pure, Env, Failure, Log, Rng};",
    "    fn t() { Env::new().check(|log: &mut Log, _rng: &mut Rng| -> Result<(), Failure> { prove_that!(1, eq(1)); Ok(()) }) }",
    "}",
  ].join("\n");
  const lines = importsInPlace(t).split("\n");
  expect(lines.length).toBe(6);
  expect(lines[0]).toBe("use expect::{eq, note, verify_that_why};");
  expect(lines[3]).toBe("    use expect::{eq, prove_that, Env, Failure, Log, Rng};");
});

test("fixImports doesn't import a runner type that another use imports", () => {
  const t = "use expect::{eq, expect_that_pure};\nuse testkit::Recorder;\nfn t(r: &mut Recorder) { prove_that!(1, eq(1)); }";
  expect(fixImports(t).split("\n")[0]).toBe("use expect::{eq, prove_that};");
});

test("importsInPlace leaves an import that spans lines, so that no line moves", () => {
  const t = "use expect::{\n    eq, expect_that_pure,\n};\nfn f() { prove_true!(x); }";
  expect(importsInPlace(t)).toBe(t);
});

test("firstError names the error that isn't about goals, and else the first goal", () => {
  const unresolved = [
    "error: `tests-the_parts-closure-1-FnOnce-call_once` has goals that its tactic doesn't prove",
    "  --> crates/util/utf8/src/tests.rt:11:22",
    "error: cannot find macro `prove_that` in this scope",
    "  --> crates/util/utf8/src/tests.rt:14:9",
    "ERROR: Build did NOT complete successfully",
  ].join("\n");
  expect(firstError(unresolved)).toBe("error: cannot find macro `prove_that` in this scope (crates/util/utf8/src/tests.rt:14:9)");
  const goals = "error: `f` has goals that its tactic doesn't prove\n  --> a.rt:3:1\n    goal f-requires, line 9 : ⟦x⟧\n";
  expect(firstError(goals)).toBe("goal f-requires, line 9 : ⟦x⟧");
});
