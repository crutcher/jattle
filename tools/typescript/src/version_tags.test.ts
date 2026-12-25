// Tests of tools/typescript/src/version_tags.ts (#1542).
import { expect, test } from "bun:test";
import { defined, newer, tagsIn } from "./version_tags.ts";

const spec = [
  "-- A lowering error's text, as Julia 1.14's.",
  "-- julia>=1.14: JuliaLowering's wording (docs/julia-versions.md).",
  "",
  "abbrev pub lowering_text : Scope → List ℕ",
  "lowering_text x = x",
  "",
  "-- julia>=1.14.",
  "data Kind : Type where",
].join("\n");

test("a tag names its minor version and the definition after its comment", () => {
  const { tags, problems } = tagsIn("S.antt", spec);
  expect(problems).toEqual([]);
  expect(tags.map((t) => [t.line, t.version, t.name])).toEqual([[2, "1.14", "lowering_text"], [7, "1.14", "Kind"]]);
});

test("a malformed tag, a tag outside a comment, and a tag with nothing after it are problems", () => {
  expect(tagsIn("S.antt", "-- julia >= 1.14: no\nf = 1").problems[0]).toContain("malformed");
  expect(tagsIn("S.antt", "-- julia≥1.14\nf = 1").problems[0]).toContain("malformed");
  expect(tagsIn("S.antt", "-- julia>=1.14.0\nf = 1").problems[0]).toContain("with no patch");
  expect(tagsIn("S.antt", "f = 1 -- julia>=1.14").tags).toHaveLength(0);
  expect(tagsIn("S.antt", "julia>=1.14 = 1").problems[0]).toContain("outside a comment");
  expect(tagsIn("S.antt", "f = 1\n-- julia>=1.14: last\n").problems[0]).toContain("no definition");
});

test("prose that says Julia 1.14 is no tag", () => {
  expect(tagsIn("S.antt", "-- as Julia 1.14 does\nf = 1")).toEqual({ tags: [], problems: [] });
});

test("defined skips the modifiers", () => {
  expect(defined("abbrev pub f : ℕ")).toBe("f");
  expect(defined("f x = x")).toBe("f");
  expect(defined("-- a comment")).toBeNull();
});

test("newer compares minor versions, and reads a release candidate as its minor", () => {
  expect(newer("1.15", "1.14.0-rc1")).toBe(true);
  expect(newer("1.14", "1.14.0-rc1")).toBe(false);
  expect(newer("1.9", "1.14")).toBe(false);
  expect(newer("2.0", "1.14")).toBe(true);
});
