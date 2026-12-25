import { expect, test } from "bun:test";
import { check_fixture, run_fixtures } from "./model.ts";

const initial = {
  active: { value: 3, world: 11, exception_root: 21 },
  caller: { value: 4, world: 12, exception_root: 22 }, pending: 9, deliveries: 0,
};

test("a fixture's expected outcome cannot authorize a broken engine", () => {
  const result = check_fixture({ name: "false acceptance evidence", variant: "wrong-world", initial, replies: [{ id: 9, answer: 42 }], rejected: [] });
  expect(result.admitted).toBe(false);
  expect(result.clauses.worlds).toBe(false);
  expect(result.expectation_met).toBe(false);
});

test("a false expected rejection cannot invalidate a correct transition", () => {
  const result = check_fixture({ name: "false rejection evidence", variant: "packed", initial, replies: [{ id: 9, answer: 42 }], rejected: ["safety"] });
  expect(result.admitted).toBe(true);
  expect(result.expectation_met).toBe(false);
});

test("the complete bounded corpus retains every intended clause distinction", () => {
  const results = run_fixtures();
  expect(results.length).toBe(10);
  expect(results.every((r) => r.expectation_met)).toBe(true);
  expect(results.filter((r) => r.admitted).length).toBe(3);
});
