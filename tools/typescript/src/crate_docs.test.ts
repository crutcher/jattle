// Tests of tools/typescript/src/crate_docs.ts: tools/python/crate_docs_test.py's cases, ported (#829), and
// the title and summary rules the Python tests left to the repository.
import { afterAll, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { cratePath } from "../lib/crate_dirs.ts";
import { containerProblems, containers, kindOf, markProblems, PENDING_MARKS, problems, unlisted } from "./crate_docs.ts";

test("kinds", () => {
  const nat = cratePath("nat");
  expect(kindOf(nat, "nat")).toBe("library");
  expect(kindOf(`${nat}/laws`, "laws")).toBe("test package");
  expect(kindOf("tests/conformance/parser/check", "parser_conformance")).toBe("test package");
  expect(kindOf("tests/drivers/nat", "nat_driver_unproved")).toBe("binary");
});

const scratch = mkdtempSync(join(tmpdir(), "crate_docs-"));
afterAll(() => rmSync(scratch, { recursive: true, force: true }));
let n = 0;

/** The problems of a library whose README is `text` (none if null), with its PROOFS.md. */
function check(text: string | null, target = "nat"): string[] {
  const pkg = `crates/c${n++}`;
  mkdirSync(join(scratch, pkg), { recursive: true });
  writeFileSync(join(scratch, pkg, "PROOFS.md"), "");
  if (text !== null) writeFileSync(join(scratch, pkg, "README.md"), text);
  return problems(pkg, target, { root: scratch, kind: "library", topLevel: true });
}

test("a complete library README passes", () => {
  const text = "# nat: naturals\n\nSummary.\n\n**Use it when** x. **Not for** y.\n\n## How it is checked\n\n## Pitfalls\n";
  expect(check(text)).toEqual([]);
});

test("missing parts are named", () => {
  expect(check(null)).toEqual(["no README.md"]);
  const found = check("# natural: numbers\n\n## Pitfalls\n");
  expect(found).toContain("the title isn't `# nat: what it is`");
  expect(found).toContain("no **Use it when**");
  expect(found).toContain("no ## How it is checked");
});

test("the title needs text after the colon, and a section starts a line", () => {
  const body = "\n**Use it when** x. **Not for** y.\n## How it is tested\n## Pitfalls\n";
  expect(check("# nat: " + body)).toEqual(["the title isn't `# nat: what it is`"]);
  expect(check("# nat:  two spaces" + body)).toEqual(["the title isn't `# nat: what it is`"]);
  expect(check("# nat: ℕ" + body)).toEqual([]);
  expect(check("# nat: x\n**Use it when** **Not for** ## How it is checked\n## Pitfalls\n")).toEqual(["no ## How it is checked"]);
});

test("a top-level library needs its PROOFS.md, and an _unproved crate says why", () => {
  const pkg = "crates/bare";
  mkdirSync(join(scratch, pkg), { recursive: true });
  // The summary is what comes before the first section; a right title names the crate, `_unproved` and all.
  writeFileSync(join(scratch, pkg, "README.md"), "# bare: x\n\nIt is fast.\n\n## Running it\n\n## How it is checked\nunproved\n");
  expect(problems(pkg, "bare_unproved", { root: scratch, kind: "binary", topLevel: true })).toEqual([
    "the title isn't `# bare_unproved: what it is`",
    "an _unproved crate's summary doesn't say why it is unproved",
  ]);
  expect(problems(pkg, "bare_unproved", { root: scratch, kind: "library", topLevel: true })).toContain("no PROOFS.md (the crate's proof ledger, #369)");
});

test("a marked root passes", () => {
  expect(markProblems("lexer", "#![total]\n#![never_panics]\n")).toEqual([]);
});

test("total with options counts", () => {
  expect(markProblems("lexer", "#![total(derives)]\n#![never_panics]\n")).toEqual([]);
});

test("each missing mark is named", () => {
  const found = markProblems("lexer", '#![targets("x86_64-linux")]\n');
  expect(found.length).toBe(2);
  expect(found[0]).toContain("#![total]");
  expect(found[1]).toContain("#![never_panics]");
});

test("a pending mark is excused", () => {
  PENDING_MARKS.set("pending_crate", ["#![total]"]);
  try {
    expect(markProblems("pending_crate", "#![never_panics]\n")).toEqual([]);
  } finally {
    PENDING_MARKS.delete("pending_crate");
  }
  expect(markProblems("pending_crate", "#![never_panics]\n").length).toBe(1);
});

test("crates and group directories are containers", () => {
  const found = containers(["crates/nat", "crates/nat/laws", "crates/verne/eval", "tests/driver"]);
  expect(found).toEqual(new Map([["crates", new Set(["nat", "verne"])], ["crates/verne", new Set(["eval"])]]));
});

test("a container README links each child", () => {
  expect(containerProblems(null, ["nat"])).toEqual(["no README.md"]);
  expect(containerProblems("[nat](nat) and [verne](verne/)", ["nat", "verne"])).toEqual([]);
  expect(containerProblems("[nat](nat)", ["nat", "eval"])).toEqual(["doesn't link eval"]);
});

test("each library under a group needs its row", () => {
  const libs = ["crates/math/nat", "crates/math/nat/testing", "crates/verne/eval"];
  const texts = new Map([["math", "| [nat](nat) | x |"], ["verne", "| [eval](eval/) | y |"]]);
  expect(unlisted(libs, texts)).toEqual(["crates/math/README.md doesn't list crates/math/nat/testing"]);
  texts.set("math", texts.get("math") + "\n| [nat_testing](nat/testing) | z |");
  expect(unlisted(libs, texts)).toEqual([]);
});
