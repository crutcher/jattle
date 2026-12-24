// Tests of tools/typescript/src/checks.ts (#1117): the table is expect's exported checks, no more, no fewer.
import { expect, test } from "bun:test";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { BARE_NAMES, CHECK_NAMES, CHECKS, rungCalls } from "./checks.ts";

const root = join(import.meta.dir, "../../..");

test("the table is expect's exported checks", () => {
  const dir = join(root, "crates/rattle/expect/src");
  const exported = readdirSync(dir).filter((f) => f.endsWith(".rt"))
    .flatMap((f) => [...readFileSync(join(dir, f), "utf8").matchAll(/#\[macro_export\]\s*\n\s*macro_rules! (\w+)/g)].map((m) => m[1] ?? ""))
    .filter((n) => /^(verify|expect|assert|prove)_(that|true|fails)/.test(n));
  expect([...exported].sort()).toEqual([...CHECK_NAMES].sort());
});

test("each check has one rung, from its qualifier", () => {
  expect(CHECKS.find((c) => c.name === "assert_fails_panics")?.rung).toBe("_panics");
  expect(CHECKS.find((c) => c.name === "prove_true")?.rung).toBe("prove_");
  expect("expect_that_pure!(log, x, eq(1)); verify_true_pure!(y)?;".match(rungCalls("_pure"))?.length).toBe(2);
  expect("my_expect_that_pure!(x)".match(rungCalls("_pure"))).toBeNull();
});

test("the bare names are the checks' stems and check_all", () => {
  expect(BARE_NAMES).toContain("verify_that");
  expect(BARE_NAMES).toContain("check_all");
  expect(BARE_NAMES).not.toContain("prove_that");
});
