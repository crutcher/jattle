// Tests of tools/typescript/src/escapes.ts, on clauses as Refine.antt and Desugar.antt write them.
import { expect, test } from "bun:test";
import { escapes, formOf, judge, SOURCES, SourceError, type Source, type State } from "./escapes.ts";

const [SUPP, HAS_DEF] = SOURCES as [Source, Source];

const REFINE = `abbrev pub Supp : ℕ → lw.Ctx → Res → Type 0
Supp zero c r = Unit {0}
Supp (suc n) c (sc.init k v (sc.block ids body)) = (k < lw.top) × Supp n c v
Supp (suc n) c (sc.take_global x) = Unit {0}
-- Definitions (#656) aren't covered: \`reval\` has no methods.
Supp (suc n) c (sc.r_fn_decl f) = ⊥
Supp (suc n) c (sc.r_new t ns cs) = ⊥
Supp (suc n) c sc.r_elem = Unit {0}
Supp (suc n) c (sc.r_method f w ns ts body) = ⊥
Links P (op ∷ []) = ⊥
`;

const DESUGAR = `-- Whether a tree defines a function or a method (#656).
abbrev pub has_def : Core → Bool
has_def (method f at ps b) = true -- #101, #102
has_def (fn_decl f) = true
has_def (app f a) = has_def f || has_def a
has_def other = false
`;

test("finds each clause of the predicate that is the escape, and no other", () => {
  expect(escapes(REFINE, SUPP).map((e) => [e.line, e.form])).toEqual([[6, "r_fn_decl"], [7, "r_new"], [9, "r_method"]]);
  expect(escapes(DESUGAR, HAS_DEF).map((e) => [e.line, e.form])).toEqual([[3, "method"], [4, "fn_decl"]]);
});

test("a comment above covers the run of clauses under it, and stops at any other line", () => {
  expect(escapes(REFINE, SUPP).map((e) => e.issues)).toEqual([[656], [656], []]);
});

test("a comment on the line is that clause's own, and the signature's comment is no clause's", () => {
  expect(escapes(DESUGAR, HAS_DEF).map((e) => e.issues)).toEqual([[101, 102], []]);
});

test("a comment of several lines counts whole, and a clause's own comes before it", () => {
  const text = "-- Not yet (#1):\n-- see #2.\nSupp n c (sc.a x) = ⊥\nSupp n c (sc.b x) = ⊥ -- #3\n";
  expect(escapes(text, SUPP).map((e) => e.issues)).toEqual([[1, 2], [3]]);
});

test("a clause that leaves out part of a form, or goes on over lines, is found", () => {
  const text = `Supp n c (sc.a x) = cond (small x) (Unit {0}) ⊥
Supp n c (sc.b x) = elim x [
    | none ↦ ⊥ -- #7
    | some y ↦ Supp n c y
  ]
Supp n c (sc.c x) =
  ⊥
Supp n c (sc.d x) = Supp n c x
`;
  expect(escapes(text, SUPP).map((e) => [e.line, e.form, e.partly, e.issues])).toEqual([
    [1, "a", true, []],
    [2, "b", true, [7]],
    [6, "c", false, []],
  ]);
});

test("a comment needs no space after its dashes, and another repository's issue is not cited", () => {
  const text = "Supp n c (sc.a x) = ⊥ --#12\nSupp n c (sc.b x) = ⊥ -- crutcher/rattle#9\n";
  expect(escapes(text, SUPP).map((e) => [e.partly, e.issues])).toEqual([[false, [12]], [false, []]]);
});

test("the form is the last argument's constructor", () => {
  expect(formOf(" (suc n) c (sc.init k v (sc.block ids body)) ")).toBe("init");
  expect(formOf(" (suc n) c sc.r_elem ")).toBe("r_elem");
  expect(formOf(" (fn_decl f) ")).toBe("fn_decl");
});

test("the best state among the issues cited is the clause's", () => {
  const e = { file: "f", line: 1, form: "x", why: "", partly: false, issues: [1, 2] };
  const state = (s: Record<number, State>) => (n: number) => s[n] ?? "unknown";
  expect(judge(e, state({ 1: "closed", 2: "open" })).state).toBe("open");
  expect(judge(e, state({ 1: "closed", 2: "closed" }))).toEqual({ state: "closed", says: "#1 is closed, #2 is closed" });
  expect(judge(e, state({ 1: "closed" })).state).toBe("unknown");
  expect(judge({ ...e, issues: [] }, state({})).state).toBe("none");
});

test("a file without the predicate is an error, not silence", () => {
  expect(() => escapes("Other x = ⊥\n", SUPP)).toThrow(SourceError);
});
