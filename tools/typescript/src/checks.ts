/**
 * `expect`'s checks, in one table for the tools (#1117, ADR 0005): `ladder.ts` counts them by rung and
 * fixes their imports, `check_names.ts` finds their bare (unqualified) names. `checks.test.ts` holds the
 * table to `expect`'s `#[macro_export]` macros, so a new check can't silently count as no rung.
 *
 * A check is `<verb>_<kind>_<qualifier>!`; the qualifier names its environment, and the rung follows it.
 */

/** The rungs, weakest first; a check's rung is its qualifier (`prove_` has none). */
export const CHECK_RUNGS = ["_panics", "_io", "_why", "_pure", "prove_"] as const;
export type CheckRung = (typeof CHECK_RUNGS)[number];

export type Check = { name: string; verb: "verify" | "expect" | "assert" | "prove"; kind: "that" | "true" | "fails"; rung: CheckRung };

function check(name: string): Check {
  const m = /^(verify|expect|assert|prove)_(that|true|fails)(?:_(pure|io|why|panics))?$/.exec(name);
  if (!m) throw new Error(`${name}: not a check's name`);
  const rung = (m[3] ? `_${m[3]}` : "prove_") as CheckRung;
  return { name, verb: m[1] as Check["verb"], kind: m[2] as Check["kind"], rung };
}

export const CHECKS: Check[] = [
  "verify_that_pure", "verify_that_why", "expect_that_pure", "expect_that_io", "assert_that_panics",
  "verify_true_pure", "expect_true_pure", "expect_true_io",
  "verify_fails_pure", "expect_fails_pure", "expect_fails_io", "assert_fails_panics",
  "prove_that", "prove_true", "prove_fails",
].map(check);

export const CHECK_NAMES: string[] = CHECKS.map((c) => c.name);

/** A pattern matching a call of any of `names`. */
export function callsOf(names: string[]): RegExp {
  return new RegExp(`(?<![\\p{L}\\p{N}_])(?:${names.join("|")})!\\(`, "gu");
}

/** A pattern matching a call of each check on `rung`. */
export function rungCalls(rung: CheckRung): RegExp {
  return callsOf(CHECKS.filter((c) => c.rung === rung).map((c) => c.name));
}

/** The names from before the qualifiers: each verb and kind with no qualifier, and `check`'s `check_all`. */
export const BARE_NAMES: string[] = [
  ...new Set(CHECKS.filter((c) => c.verb !== "prove").map((c) => `${c.verb}_${c.kind}`)),
  "check_all",
];
