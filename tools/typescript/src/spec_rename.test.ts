// Tests of tools/typescript/src/spec_rename.ts (#2307): the four slips of #1762's hand-run renames, and the rest.
import { expect, test } from "bun:test";
import { renameText, RenameError, specSpans } from "./spec_rename.ts";

const FACTS = "Rattle.facts.specs.Lemmas.Lists";

test("a name, not a longer name that starts with it", () => {
  const [out, n] = renameText("x = all2 r xs ys && all2-len r\nall2' = 1\n", false, "all2", "same_by");
  expect(n).toBe(1);
  expect(out).toBe("x = same_by r xs ys && all2-len r\nall2' = 1\n");
});

test("a qualified use loses its qualifier when the name moves, and the import is added", () => {
  const src = "from Rattle.types.specs.Fast use empty, all2\nuse Rattle.types.specs.GSearch as sse\n\npub l : sse.all2 E xs ys ≡ true\n";
  const [out] = renameText(src, false, "all2", "same_by", { to: FACTS });
  expect(out).toBe(
    `from Rattle.types.specs.Fast use empty\nuse Rattle.types.specs.GSearch as sse\nfrom ${FACTS} use same_by\n\npub l : same_by E xs ys ≡ true\n`,
  );
});

test("without --to, a qualified use keeps its qualifier and the list renames", () => {
  const [out] = renameText("from M use a, old\n\nx = m.old y\n", false, "old", "new");
  expect(out).toBe("from M use a, new\n\nx = m.new y\n");
});

test("slip 1: a Rattle item of the same name is untouched; its contract is renamed", () => {
  const src = [
    "ghost { use Rattle.types.specs.Fast as sf };",
    "/// Each element (`sf.all2 (sf.fast_sub f …)`).",
    "fn all2(f: usize) -> bool",
    "    ensures { result ≡ sf.all2 (λ x y. sf.fast_sub f x y) xs.now ys.now }",
    "{",
    "    all2(f)",
    "}",
    "",
  ].join("\n");
  const [out, n] = renameText(src, true, "all2", "same_by", { to: FACTS });
  expect(n).toBe(2);
  expect(out).toContain("fn all2(f: usize) -> bool");
  expect(out).toContain("    all2(f)\n");
  expect(out).toContain("ensures { result ≡ same_by (λ x y.");
  expect(out).toContain(`ghost { from ${FACTS} use same_by };`);
});

test("slip 2: a use list over several lines drops the name, and nothing is imported from the old module", () => {
  const src = "from Rattle.types.specs.Kinds use kinds, kinds_node, splittable,\n    stable_node, tuplish_node, any_by\nfrom X use y\n\nx = any_by p xs\n";
  const [out] = renameText(src, false, "any_by", "some_by", { to: FACTS });
  expect(out).toBe(
    `from Rattle.types.specs.Kinds use kinds, kinds_node, splittable,\n    stable_node, tuplish_node\nfrom X use y\nfrom ${FACTS} use some_by\n\nx = some_by p xs\n`,
  );
});

test("NEW joins a one-line list from the module", () => {
  const [out] = renameText(`from ${FACTS} use every\nfrom M use any_by\n\nx = any_by p xs\n`, false, "any_by", "some_by", { to: FACTS });
  expect(out).toBe(`from ${FACTS} use every, some_by\n\nx = some_by p xs\n`);
});

test("slip 4: one argument, `args_by p xs` as `every (arg_by p) xs`", () => {
  const src = "x = args_by (λ k. true) xs && sg.args_by q ys\n";
  const [out, n] = renameText(src, false, "args_by", "every (arg_by $1)", { to: FACTS, imports: ["every"] });
  expect(n).toBe(2);
  expect(out).toBe(`from ${FACTS} use every\nx = every (arg_by (λ k. true)) xs && every (arg_by q) ys\n`);
});

test("a definition is an error, unless --delete-def", () => {
  const src = "from M use a\n\n-- Every element.\nabbrev pub all_by : (ℕ → Bool) → List ℕ → Bool\nall_by p [] = true\nall_by p (x ∷ xs) = p x && all_by p xs\n\nx = all_by q ys\n";
  expect(() => renameText(src, false, "all_by", "every", { to: FACTS })).toThrow(RenameError);
  const [out] = renameText(src, false, "all_by", "every", { to: FACTS, deleteDef: true });
  expect(out).toBe(`from M use a\nfrom ${FACTS} use every\n\nx = every q ys\n`);
});

test("spec spans of a .rt file: ghost lines, contract braces and comments, not code", () => {
  const src = "ghost { use A as a };\nfn f() ensures { a.x } { x() } // x\n";
  const spans = specSpans(src).map(([s, e]) => src.slice(s, e));
  expect(spans).toEqual(["ghost { use A as a }", "ensures { a.x }", "// x"]);
});

test("the name leaves the middle or the front of a list", () => {
  const [mid] = renameText("from M use a, old, b\n\nx = old\n", false, "old", "nw", { to: "N" });
  expect(mid).toBe("from M use a, b\nfrom N use nw\n\nx = nw\n");
  const [front] = renameText("from M use old, b\n\nx = old\n", false, "old", "nw", { to: "N" });
  expect(front).toBe("from M use b\nfrom N use nw\n\nx = nw\n");
  const [alone] = renameText("from M use old\n\nx = old\n", false, "old", "nw", { to: "N" });
  expect(alone).toBe("from N use nw\n\nx = nw\n");
});

test("a use with no argument to take is left, and reported", () => {
  const left: string[] = [];
  const [out, n] = renameText("-- (`sg.args_by` of it)\nx = sg.args_by p xs\n", false, "args_by", "every (arg_by $1)", { to: "F", imports: ["every"] }, left);
  expect(n).toBe(1);
  expect(out).toContain("-- (`sg.args_by` of it)\n");
  expect(out).toContain("x = every (arg_by p) xs");
  expect(left.length).toBe(1);
});
