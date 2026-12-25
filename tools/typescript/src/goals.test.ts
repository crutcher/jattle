// Tests of tools/typescript/lib/devout.ts and src/goals.ts: tools/python/devout_test.py's cases, ported
// (#829), and the summary goals.py printed. (goals.py had no test of its own.)
import { expect, test } from "bun:test";
import { ANSI, fields, parse } from "../lib/devout.ts";
import { summarize } from "./goals.ts";

const SAMPLE = `\x1b[31merror\x1b[0m: \`scan-word\` has goals that its tactic doesn't prove
  --> crates/lexer/src/scan.rt:12:1
      requires : ⟦start < length text⟧
      loop-i : { invariant : ⟦i ≤ n⟧; measure : ℕ; }
    goal returns, line 20 : ⟦(result ≡ word text start)⟧
      -- no longer known: loop-i
      push : { ensures : ⟦value : x; length : y⟧; }
    goal returns-2, line 24 : ⟦result ≡ none⟧
    otherwise answer each goal in proofs/, like this:
error: expected \`)\`
  --> crates/lexer/src/scan.rt:30:4
`;

test("goals and their facts", () => {
  const items = parse(SAMPLE.replace(ANSI, ""));
  expect(items.map((i) => i.kind)).toEqual(["goals", "error"]);
  const first = items[0];
  if (first?.kind !== "goals") throw new Error("not goals");
  expect([first.fn, first.loc]).toEqual(["scan-word", "crates/lexer/src/scan.rt:12:1"]);
  expect(first.goals.map((g) => [g.goal, g.line, g.claim])).toEqual([
    ["returns", "20", "⟦(result ≡ word text start)⟧"],
    ["returns-2", "24", "⟦result ≡ none⟧"],
  ]);
  expect(first.goals[0]?.facts).toEqual(new Map([["requires", ["requires"]], ["loop-i", ["loop-i.invariant", "loop-i.measure"]]]));
  // A fact that is no longer known is dropped; one learned later is added.
  expect(first.goals[1]?.facts).toEqual(new Map([["requires", ["requires"]], ["push", ["push.ensures.value", "push.ensures.length"]]]));
  const second = items[1];
  expect(second?.kind === "error" && second.text.startsWith("error: expected `)`")).toBe(true);
});

test("fields", () => {
  expect(fields("{ a : T; b : { c : U; }; }", "k.")).toEqual(["k.a", "k.b.c"]);
  expect(fields("ℕ", "k.")).toEqual(["k"]);
});

test("the summary, with a skeleton", () => {
  const [out, n] = summarize(SAMPLE.replace(ANSI, ""), "lexer", { skeleton: true });
  expect(n).toBe(2);
  expect(out.join("\n")).toBe(`scan-word  (crates/lexer/src/scan.rt:12:1)
  returns, line 20
    claim: ⟦(result ≡ word text start)⟧
    requires: requires
    loop-i: invariant, measure
  returns-2, line 24
    claim: ⟦result ≡ none⟧
    requires: requires
    push: ensures.value, ensures.length

error: expected \`)\`
  --> crates/lexer/src/scan.rt:30:4

from Rattle.lexer.crate.needs use
    scan-word-returns-goal, scan-word-returns-2-goal

pub scan-word-returns {𝓁} : scan-word-returns-goal {𝓁}
scan-word-returns known = ?

pub scan-word-returns-2 {𝓁} : scan-word-returns-2-goal {𝓁}
scan-word-returns-2 known = ?
2 open goal(s)`);
});

test("full prints one goal's block", () => {
  const [out] = summarize(SAMPLE.replace(ANSI, ""), "CRATE", { full: "scan-word-returns-2" });
  expect(out.join("\n")).toContain("      push : { ensures : ⟦value : x; length : y⟧; }\n    goal returns-2, line 24 : ⟦result ≡ none⟧");
});

test("a claim is cut at 300 code points, not UTF-16 units", () => {
  const claim = "𝓁".repeat(301);
  const [out] = summarize(`error: \`f\` has goals that its tactic doesn't prove\n  --> a.rt:1:1\n    goal g, line 1 : ${claim}\n`, "CRATE");
  expect(out[2]).toBe(`    claim: ${"𝓁".repeat(300)}`);
});
