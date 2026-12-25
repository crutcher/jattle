// Tests of tools/typescript/src/fix_dev.ts: tools/python/fix_dev_test.py's cases, ported (#829).
import { expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { addImport, apply, applyOrder, misordered, moveUp, wanted } from "./fix_dev.ts";

const OUTPUT = `\x1b[31merror\x1b[0m: \`false\` is not in scope: add \`from std.Bool use false\`, or add \`false\` to a list of names from \`std.Bool\` that is there
  --> crates/x/proofs/A.antt:12:5
error: \`⊎\` is not in scope; it is a name part of the operator \`◌⊎◌\`, which module \`std.Logic\` has but no \`use\` line brings in: add \`from std.Logic use ◌⊎◌\`
   --> crates/x/proofs/A.antt:20:9
error: \`suc\` is applied to arguments in a pattern, but no constructor \`suc\` is in scope: add \`from Prim.Native.Nat use suc\` (module …)
   --> crates/x/specs/B.antt:3:1
error: \`false\` is not in scope: add \`from std.Bool use false\`
  --> crates/x/proofs/A.antt:30:5
error: as printed, the two types differ
  --> crates/x/proofs/A.antt:40:1
`;

function withDir<T>(f: (dir: string) => T): T {
  const dir = mkdtempSync(join(tmpdir(), "fix_dev-"));
  try {
    return f(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("reads each suggestion once, with its file", () => {
  expect(wanted(OUTPUT)).toEqual([
    ["crates/x/proofs/A.antt", "std.Bool", "false"],
    ["crates/x/proofs/A.antt", "std.Logic", "◌⊎◌"],
    ["crates/x/specs/B.antt", "Prim.Native.Nat", "suc"],
  ]);
});

test("extends a one-line import of the module", () => {
  expect(addImport(["from std.Bool use true", "", "f : Bool"], "std.Bool", "false")).toEqual(["from std.Bool use true, false", "", "f : Bool"]);
});

test("inserts after the last import and its continuation", () => {
  const lines = ["-- A file.", "from A use x", "from B use", "    y, z", "", "f : T"];
  expect(addImport(lines, "C", "w")).toEqual(["-- A file.", "from A use x", "from B use", "    y, z", "from C use w", "", "f : T"]);
});

test("inserts after a mod line with no import", () => {
  const lines = ["from RattleGenerated.Prelude use ThisTarget", "mod P ⦃this_target : ThisTarget⦄ where", "", "x = 1"];
  expect(addImport(lines, "std.Bool", "true")[2]).toBe("from std.Bool use true");
});

test("leaves a name already imported", () => {
  const lines = ["from std.Bool use true, false", "f : Bool"];
  expect(addImport(lines, "std.Bool", "false")).toEqual(lines);
});

test("does not extend a continued import", () => {
  expect(addImport(["from M use", "    a, b", "x = 1"], "M", "c")).toEqual(["from M use", "    a, b", "from M use c", "x = 1"]);
});

test("a line's width is counted in code points, as Python's len", () => {
  // 𝓁 is one code point and two UTF-16 units: the line, the name and ", " make 120 code points exactly.
  const line = "from M use " + "𝓁".repeat(57) + ", " + "a".repeat(47);
  expect([...line].length + 1 + 2).toBe(120);
  expect(addImport([line, "x = 1"], "M", "b")).toEqual([line + ", b", "x = 1"]);
  expect(addImport([line + "a", "x = 1"], "M", "b")).toEqual([line + "a", "from M use b", "x = 1"]);
});

test("writes the file and reports it", () =>
  withDir((d) => {
    const path = join(d, "A.antt");
    writeFileSync(path, "from std.Bool use true\n\nf : Bool\n");
    const done = apply([
      [path, "std.Bool", "false"],
      [path, "std.Logic", "◌⊎◌"],
    ]);
    expect(readFileSync(path, "utf8")).toBe("from std.Bool use true, false\nfrom std.Logic use ◌⊎◌\n\nf : Bool\n");
    expect(done.length).toBe(2);
  }));

test("a dry run changes nothing", () =>
  withDir((d) => {
    const path = join(d, "A.antt");
    writeFileSync(path, "x = 1\n");
    apply([[path, "std.Bool", "false"]], true);
    expect(readFileSync(path, "utf8")).toBe("x = 1\n");
  }));

const ORDER = `error: \`helper\` is not in scope: the file declares it further down, at line 7, and a declaration sees only what stands above it or in its \`mutual\` block
  --> crates/x/specs/A.antt:3:10
`;

test("reads the name and both lines", () => {
  expect(misordered(ORDER)).toEqual([["crates/x/specs/A.antt", "helper", 7, 3]]);
});

test("moves the definition with its comment above its user", () => {
  const lines = ["from M use x", "", "abbrev pub user : ℕ", "user = helper", "", "-- A helper.", "abbrev pub helper : ℕ", "helper = 1", "", "tail = 2"];
  expect(moveUp(lines, 7, 4)).toEqual([
    "from M use x",
    "",
    "-- A helper.",
    "abbrev pub helper : ℕ",
    "helper = 1",
    "",
    "abbrev pub user : ℕ",
    "user = helper",
    "",
    "tail = 2",
  ]);
});

test("leaves an indented definition", () => {
  const lines = ["user = h", "", "abbrev mutual", "  h : ℕ", "  h = 1"];
  expect(moveUp(lines, 4, 1)).toEqual(lines);
});

test("leaves one already above", () => {
  const lines = ["helper = 1", "", "user = helper"];
  expect(moveUp(lines, 1, 3)).toEqual(lines);
});

test("the user inside a block finds its top line", () => {
  const lines = ["abbrev pub user : ℕ → ℕ", "user zero = helper", "user (suc n) = helper", "", "helper : ℕ", "helper = 1"];
  expect(moveUp(lines, 5, 3)).toEqual(["helper : ℕ", "helper = 1", "", "abbrev pub user : ℕ → ℕ", "user zero = helper", "user (suc n) = helper", ""]);
});

test("one move a round, written to the file", () =>
  withDir((d) => {
    const path = join(d, "A.antt");
    writeFileSync(path, "user = helper\n\nhelper = 1\n\nother = 2\n");
    const done = applyOrder([
      [path, "helper", 3, 1],
      [path, "other", 5, 1],
    ]);
    expect(done).toEqual([`${path}: helper moved above line 1`]);
    expect(readFileSync(path, "utf8")).toBe("helper = 1\n\nuser = helper\n\nother = 2\n");
  }));

// A real `.dev` output, colour and Bazel's progress lines kept (timestamps dropped): utf8's
// proofs/Invariants.antt with `from std.Path use ◌≡◌` and `◌*◌` taken out. AnTT suggests the line for
// `≡` (twice) and not for `*`, and the one-line import of RattleGenerated.Prelude in the header grows.
const REAL = readFileSync(join(import.meta.dir, "fix_dev_testdata", "utf8_dev.txt"), "utf8");

test("a saved real .dev output: one import, once", () =>
  withDir((d) => {
    expect(wanted(REAL)).toEqual([["crates/util/utf8/proofs/Invariants.antt", "RattleGenerated.Prelude", "◌≡◌"]]);
    expect(misordered(REAL)).toEqual([]);
    const path = join(d, "crates/util/utf8/proofs/Invariants.antt");
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, "from RattleGenerated.Prelude use ThisTarget\nmod invariants ⦃this_target : ThisTarget⦄ where\n\nfrom native.List use drop\n\nx = 1\n");
    expect(apply(wanted(REAL), false, d)).toEqual(["crates/util/utf8/proofs/Invariants.antt: from RattleGenerated.Prelude use ◌≡◌"]);
    expect(readFileSync(path, "utf8")).toBe(
      "from RattleGenerated.Prelude use ThisTarget, ◌≡◌\nmod invariants ⦃this_target : ThisTarget⦄ where\n\nfrom native.List use drop\n\nx = 1\n",
    );
  }));
