// Tests of tools/typescript/src/ladder.ts (#1021).
import { expect, test } from "bun:test";
import { parseBuild } from "../lib/repo.ts";
import { callArgs, countRungs, crateOf, emptyStrict, fixImports, order, proved, unproved, type Crate } from "./ladder.ts";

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

