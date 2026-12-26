import { describe, expect, test } from "bun:test";

import {
  isCompatible, buildBazel, compareVersions, crateName, generated, libraryName, manifest, type Manifest, ManifestError, moduleBazel,
  moduleName, packageName, parse, scopeOf, toToml,
} from "./manifest.ts";

const COMMIT = "a".repeat(40);

function text(pkg = "", tables = "", change: Record<string, string> = {}): string {
  const fields = { name: '"acme/thing"', version: '"1.2.3"', description: '"A thing"', license: '"MIT"', ...change };
  const body = Object.entries(fields).map(([k, v]) => `${k} = ${v}\n`).join("");
  return `[package]\n${body}${pkg}[toolchain]\nrattle = "${COMMIT}"\nrules = "0.1.0"\n${tables}`;
}

test("round trip", () => {
  const deps = '[dependencies]\n"a/b" = "0.1.0"\n[test-dependencies]\n"a/c" = "0.2.0"\n';
  const tables = deps + "[build]\nconst_eval = true\nstd = false\n";
  const m = parse(text('keywords = ["x"]\nrepository = "https://example.com/r"\n', tables));
  expect(parse(toToml(m))).toEqual(m);
  expect(toToml(parse(toToml(m)))).toBe(toToml(m));
});

test("the generated files are the Python's", () => {
  const m = manifest({
    name: "acme/thing", version: "1.0.0", description: 'é "q"\t\x7f', license: "MIT", rattle: COMMIT, std: false,
    dependencies: { "a/z": "1.0.0", "a/b": "0.1.0" }, testDependencies: { "a/c": "0.2.0" },
    build: { threads: 2, large: false, axioms: ["a.b", "c*"] },
  });
  expect(toToml(m)).toBe(
    `[package]\nname = "acme/thing"\nversion = "1.0.0"\ndescription = "é \\"q\\"\\u0009\\u007f"\nlicense = "MIT"\n` +
      `kind = "library"\n\n[toolchain]\nrattle = "${COMMIT}"\nrules = "0.1.0"\n\n[dependencies]\n"a/b" = "0.1.0"\n"a/z" = "1.0.0"\n\n` +
      `[test-dependencies]\n"a/c" = "0.2.0"\n\n[build]\naxioms = ["a.b", "c*"]\nlarge = false\nthreads = 2\nstd = false\n`,
  );
  expect(moduleBazel(m)).toBe(
    'module(name = "acme.thing", version = "1.0.0")\n\nbazel_dep(name = "rattle")\n' +
      'bazel_dep(name = "maston.rules", version = "0.1.0")\n' +
      'bazel_dep(name = "a.b", version = "0.1.0")\nbazel_dep(name = "a.c", version = "0.2.0")\n' +
      'bazel_dep(name = "a.z", version = "1.0.0")\n',
  );
  expect(buildBazel(m)).toBe(
    'load("@maston.rules//:defs.bzl", "rattle_library")\n\nrattle_library(\n    name = "thing",\n' +
      '    visibility = ["//visibility:public"],\n    deps = ["@a.b//:b", "@a.z//:z"],\n' +
      '    test_deps = ["@a.c//:c"],\n    axioms = ["a.b", "c*"],\n    large = False,\n    threads = 2,\n)\n',
  );
});

test("names", () => {
  expect([moduleName("a/b"), packageName("a.b"), crateName("a/b"), scopeOf("a/b")]).toEqual(["a.b", "a/b", "b", "a"]);
});

test.each(["thing", "Acme/thing", "acme/thing/x", "acme/", "/thing", "acme/th-ing", "acme/thing\\n"])(
  "names are scoped: %s",
  (name) => expect(() => parse(text("", "", { name: `"${name}"` }))).toThrow(ManifestError),
);

test.each([
  '[dependencies]\n"thing" = "0.1.0"\n',
  '[dependencies]\n"a/types" = "0.1.0"\n"b/types" = "0.1.0"\n',
  '[dependencies]\n"a/types" = "0.1.0"\n[test-dependencies]\n"b/types" = "0.1.0"\n',
  '[dependencies]\n"b/thing" = "0.1.0"\n',
  '[dependencies]\n"acme/thing" = "0.1.0"\n',
])("dependency names: %s", (tables) => expect(() => parse(text("", tables))).toThrow(ManifestError));

test("both tables' versions are checked", () => {
  const tables = '[dependencies]\n"a/b" = "nonsense"\n[test-dependencies]\n"a/b" = "0.1.0"\n';
  expect(() => parse(text("", tables))).toThrow(ManifestError);
});

test("version order", () => {
  const order = [
    "0.9.0", "1.0.0-1", "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta.2", "1.0.0-beta.11",
    "1.0.0-rc.1", "1.0.0", "1.0.1", "1.2.0", "1.10.0", "2.0.0",
  ];
  const mixed = [...order.filter((_, i) => i % 2), ...order.filter((_, i) => !(i % 2))];
  expect(mixed.sort(compareVersions)).toEqual(order);
});

test.each(["1.2", "01.2.3", "1.2.3+build", "v1.2.3", "1.2.3-", "1.2.3\n", "١.0.0"])("bad version %j", (v) => {
  expect(() => compareVersions(v, "1.0.0")).toThrow(ManifestError);
});

test.each(['x")\nprint("pwned")\n#', 'quote " and \\ backslash', "tab\tcr\r nul\x00 del\x7f", '"""', "[build]\nstd = false"])(
  "a description stays out of Starlark: %j",
  (description) => {
    const m = manifest({ name: "acme/thing", version: "1.0.0", description, license: "MIT", rattle: COMMIT });
    expect(parse(toToml(m))).toEqual(m);
    for (const generated of [moduleBazel(m), buildBazel(m)]) {
      expect(generated).not.toContain("pwned");
      expect(generated).not.toContain(description);
    }
  },
);

test.each([
  'axioms = ["a\\"], evil = [\\""]',
  'unproved = ["a\\nprint(1)"]',
  'unproved = ["a\\n"]',
  "unproved_tests = [1]",
  'needs_type_depth = "1"',
  "needs_type_depth = true",
  'const_eval = "True, srcs = []"',
  'srcs = ["x"]',
  "proved = false",
  '"name = 1, x" = true',
  'std = "no"',
  "__proto__ = true",
  "constructor = true",
  "threads = 2.0",
  "threads = 2e0",
  "threads = +2.0",
  "threads = inf",
  "threads = nan",
  "threads = 1979-01-01",
  "unproved = 1.5",
  "std = 1.0",
])("[build] refuses %s", (line) => {
  expect(() => parse(text("", `[build]\n${line}\n`))).toThrow(ManifestError);
});

test("a float is refused as the wrong type", () => {
  expect(() => parse(text("", "[build]\nthreads = 2.0\n"))).toThrow("build.threads has to be a int");
  // What only looks like one, in a string or a comment, is left alone.
  const m = parse(text("", "[build]\nthreads = 2 # = 2.0\n", { description: '"v = 2.0, [1e3]"' }));
  expect(m.description).toBe("v = 2.0, [1e3]");
});

describe("duplicates are refused", () => {
  test.each([
    text('name = "acme/other"\n'),
    text('"name" = "acme/other"\n'),
    text("", "[build]\nlarge = true\nlarge = false\n"),
    text("", '[dependencies]\n"a/b" = "0.1.0"\n"a/b" = "0.2.0"\n'),
    text("", '[dependencies]\n"a/b" = "0.1.0"\n[dependencies]\n"a/c" = "0.2.0"\n'),
    text("", "[package]\n"),
    'package = { name = "x" }\n' + text(),
  ])("%#", (document) => expect(() => parse(document)).toThrow("doesn't parse"));
});

test.each([
  text("", "[scripts]\n"),
  text('authors = "me"\n'),
  text("", 'extra = "x"\n'),
  text("", "", { keywords: "[1]" }),
  text("", "", { keywords: '["a\\n"]' }),
  text("", "", { description: "1" }),
  text("", "", { description: '"\\x41"' }),
  'dependencies = "a"\n' + text(),
  "build = 1.5\n" + text(),
  "package = 1\n",
  "[package\n",
  "\ufeff" + text(),
  "__proto__ = 1\n" + text(),
])("unknown keys and types: %#", (document) => expect(() => parse(document)).toThrow(ManifestError));

// AnTT libraries and the rules.

const SIX = { name: "acme/six", version: "0.1.0", description: "Six", license: "MIT", rattle: COMMIT, kind: "theory" };
const six = (more: Partial<Manifest> = {}): Manifest => manifest({ ...SIX, ...more });
const files = (m: Manifest) => Object.fromEntries(generated(m));
const project = (m: Manifest) => JSON.parse(files(m)["antt-project.json"]!) as Record<string, unknown>;

test("a theory's files, byte for byte", () => {
  const m = six({
    antt: ["reals", "std", "native"],
    theories: { "other/numbers": "0.2.0", "acme/numbers": "0.1.0" },
    build: { axioms: ["Prim.Axiom.lem"] },
  });
  expect(toToml(m)).toBe(
    `[package]\nname = "acme/six"\nversion = "0.1.0"\ndescription = "Six"\nlicense = "MIT"\nkind = "theory"\n\n` +
      `[toolchain]\nrattle = "${COMMIT}"\nrules = "0.1.0"\nantt = ["std", "native", "reals"]\n\n` +
      `[theories]\n"acme/numbers" = "0.1.0"\n"other/numbers" = "0.2.0"\n\n[build]\naxioms = ["Prim.Axiom.lem"]\n`,
  );
  expect(parse(toToml(m))).toEqual(m);
  expect([...generated(m).keys()]).toEqual(["MODULE.bazel", "BUILD.bazel", "antt-project.json"]);
  expect(moduleBazel(m)).toBe(
    'module(name = "acme.six", version = "0.1.0")\n\nbazel_dep(name = "rattle")\n' +
      'bazel_dep(name = "maston.rules", version = "0.1.0")\nbazel_dep(name = "acme.numbers", version = "0.1.0")\n' +
      'bazel_dep(name = "other.numbers", version = "0.2.0")\n',
  );
  expect(buildBazel(m)).toBe(`load("@maston.rules//:defs.bzl", "antt_theory")

antt_theory(
    name = "six",
    visibility = ["//visibility:public"],
    library_name = "acme_six",
    folder = "theories/acme/six",
    theories = ["@acme.numbers//:numbers", "@other.numbers//:numbers"],
    toolchain = ["@rattle//antt:reals"],
    axioms = ["Prim.Axiom.lem"],
)
`);
  expect(files(m)["antt-project.json"]).toBe(`{
  "name": "acme_six",
  "mounts": {
    "std": "../../../antt/lib",
    "native": "../../../antt/lib/native",
    "reals": "../../../antt/lib/reals",
    "acme_numbers": "../../acme/numbers",
    "other_numbers": "../../other/numbers"
  },
  "native-extensions": [
    "nat"
  ],
  "axioms": [
    "Prim.Axiom.lem"
  ]
}
`);
});

test("what holds nothing is left out", () => {
  const m = six({ build: { axioms: [] } });
  expect(files(m)["antt-project.json"]).toBe('{\n  "name": "acme_six"\n}\n');
  expect(buildBazel(m)).toBe(
    'load("@maston.rules//:defs.bzl", "antt_theory")\n\nantt_theory(\n    name = "six",\n' +
      '    visibility = ["//visibility:public"],\n    library_name = "acme_six",\n    folder = "theories/acme/six",\n)\n',
  );
  expect(toToml(six())).toEndWith('rules = "0.1.0"\nantt = []\n');
  expect(parse(toToml(six()))).toEqual(six());
});

test("AnTT's libraries: their folders, order, extensions and toolchain", () => {
  const all = ["reals_classical", "reals", "seplogic", "collections", "text", "native", "std"];
  const m = six({ antt: all });
  expect(m.antt).toEqual([...all].reverse());
  expect(Object.entries(project(m)["mounts"] as object)).toEqual([
    ["std", "../../../antt/lib"],
    ["native", "../../../antt/lib/native"],
    ["text", "../../../antt/lib/native-text"],
    ["collections", "../../../antt/port/collections"],
    ["seplogic", "../../../antt/port/seplogic"],
    ["reals", "../../../antt/lib/reals"],
    ["reals_classical", "../../../antt/lib/reals-classical"],
  ]);
  expect(buildBazel(m)).toContain('toolchain = ["@rattle//antt:reals", "@rattle//antt:reals_classical"],');
  const extensions = (antt: string[]) => project(six({ antt }))["native-extensions"];
  expect(extensions(all)).toEqual(["nat", "char", "string"]);
  for (const one of ["native", "reals", "reals_classical"]) expect(extensions([one])).toEqual(["nat"]);
  expect(extensions(["std", "collections", "seplogic"])).toBeUndefined();
  // A manifest may have them in any order; what maston writes has this one.
  const read = parse(toToml(six()).replace("antt = []", 'antt = ["native", "std"]'));
  expect(read.antt).toEqual(["std", "native"]);
});

test("library names: a scope has no `_`, and AnTT's own keep theirs", () => {
  expect([libraryName("acme/six"), libraryName("acme/big_nat"), libraryName("antt/solver")]).toEqual([
    "acme_six", "acme_big_nat", "solver",
  ]);
  for (const kind of ["library", "theory"]) {
    expect(() => manifest({ ...SIX, kind, name: "ac_me/six" })).toThrow("isn't SCOPE/CRATE");
  }
  const m = six({ name: "antt/solver", theories: { "antt/other": "1.0.0" } });
  expect(buildBazel(m)).toContain('library_name = "solver",\n    folder = "theories/antt/solver",');
  expect(project(m)).toEqual({ name: "solver", mounts: { other: "../../antt/other" } });
});

test("a crate's theories: in [theories], in MODULE.bazel and in BUILD.bazel", () => {
  const m = manifest({
    name: "acme/thing", version: "1.0.0", description: "A thing", license: "MIT", rattle: COMMIT,
    dependencies: { "a/b": "0.1.0" }, testDependencies: { "a/c": "0.2.0" },
    theories: { "z/six": "0.3.0", "acme/numbers": "0.1.0" }, build: { large: true },
  });
  expect(toToml(m)).toContain(
    '[test-dependencies]\n"a/c" = "0.2.0"\n\n[theories]\n"acme/numbers" = "0.1.0"\n"z/six" = "0.3.0"\n\n[build]\n',
  );
  expect(parse(toToml(m))).toEqual(m);
  expect([...generated(m).keys()]).toEqual(["MODULE.bazel", "BUILD.bazel"]);
  expect(moduleBazel(m).split("\n").slice(4, -1).map((l) => l.split('"')[1])).toEqual(["a.b", "a.c", "acme.numbers", "z.six"]);
  expect(buildBazel(m)).toContain(
    '    test_deps = ["@a.c//:c"],\n    theories = ["@acme.numbers//:numbers", "@z.six//:six"],\n    large = True,\n',
  );
  // A theory's name is not a crate's.
  expect(() => manifest({ ...m, theories: { "z/b": "1.0.0", "z/thing": "1.0.0" } })).not.toThrow();
});

const RULES = { name: "maston/rules", version: "0.1.0", description: "Rules", license: "MIT", rattle: COMMIT, kind: "rules" };

test("the rules' files, byte for byte", () => {
  const m = manifest(RULES);
  expect(toToml(m)).toBe(
    `[package]\nname = "maston/rules"\nversion = "0.1.0"\ndescription = "Rules"\nlicense = "MIT"\nkind = "rules"\n\n` +
      `[toolchain]\nrattle = "${COMMIT}"\n`,
  );
  expect(parse(toToml(m))).toEqual(m);
  expect(files(m)).toEqual({
    "MODULE.bazel": 'module(name = "maston.rules", version = "0.1.0")\n\nbazel_dep(name = "rattle")\n',
    "BUILD.bazel": 'exports_files(["defs.bzl"])\n',
  });
});

const theoryText = toToml(six({ antt: ["std"] }));
const withLines = (tables: string) => theoryText + tables;

test.each([
  ["a theory with no antt", theoryText.replace('antt = ["std"]\n', ""), "a theory needs toolchain.antt"],
  ["antt that isn't a list", theoryText.replace('["std"]', '"std"'), "wrong type"],
  ["an unknown library", theoryText.replace('"std"', '"prelude"'), "each once"],
  ["a library twice", theoryText.replace('"std"', '"std", "std"'), "each once"],
  ["no rules", theoryText.replace('rules = "0.1.0"\n', ""), "toolchain.rules"],
  ["rules that are no version", theoryText.replace('"0.1.0"\nantt', '"one"\nantt'), "isn't a version"],
  ["a crate", withLines('[dependencies]\n"a/b" = "0.1.0"\n'), "can't depend on a crate"],
  ["a test crate", withLines('[test-dependencies]\n"a/b" = "0.1.0"\n'), "can't depend on a crate"],
  ["itself", withLines('[theories]\n"acme/six" = "0.1.0"\n'), "itself"],
  ["a theory with no scope", withLines('[theories]\n"six" = "0.1.0"\n'), "isn't SCOPE/CRATE"],
  ["a `_` in a theory's scope", withLines('[theories]\n"a_b/c" = "0.1.0"\n'), "isn't SCOPE/CRATE"],
  ["a theory's bad version", withLines('[theories]\n"a/b" = "1"\n'), "isn't a version"],
  ["a version that is no string", withLines('[theories]\n"a/b" = 1\n'), "wrong type"],
  ["another [build] key", withLines("[build]\nlarge = true\n"), "doesn't take `large`"],
  ["std in [build]", withLines("[build]\nstd = false\n"), "only for a crate"],
  ["an axiom with no `.`", withLines('[build]\naxioms = ["lem"]\n'), "whole names"],
  ["another kind", theoryText.replace('"theory"', '"proof"'), "library, theory or rules"],
  ["the rules under another name", toToml(manifest(RULES)).replace("maston/rules", "acme/rules"), "only package"],
  ["maston/rules as a theory", theoryText.replace("acme/six", "maston/rules"), "only package"],
  ["rules with rules", toToml(manifest(RULES)) + 'rules = "0.1.0"\n', "for libraries and theories"],
  ["rules with antt", toToml(manifest(RULES)) + 'antt = ["std"]\n', "only for a theory"],
  ["rules with a crate", toToml(manifest(RULES)) + '[dependencies]\n"a/b" = "0.1.0"\n', "can't depend on a crate"],
  ["rules with a theory", toToml(manifest(RULES)) + '[theories]\n"a/b" = "0.1.0"\n', "no theories or [build]"],
  ["rules with [build]", toToml(manifest(RULES)) + "[build]\nlarge = true\n", "no theories or [build]"],
  ["a crate with antt", text("", 'antt = ["std"]\n'), "only for a theory"],
  ["a crate with no rules", text().replace('rules = "0.1.0"\n', ""), "toolchain.rules"],
  ["a name as crate and theory", text("", '[dependencies]\n"a/b" = "0.1.0"\n[theories]\n"a/b" = "0.1.0"\n'), "both a crate and a theory"],
  ["a test crate as a theory", text("", '[test-dependencies]\n"a/b" = "0.1.0"\n[theories]\n"a/b" = "0.1.0"\n'), "both a crate and a theory"],
])("refused: %s", (_, document, message) => {
  expect(() => parse(document)).toThrow(ManifestError);
  expect(() => parse(document)).toThrow(message);
});

test.each([
  ["0.1.0", "0.1.0", true],
  ["0.1.0", "0.1.9", true],
  ["0.1.0", "0.2.0", false],
  ["0.1.2", "0.1.1", false],
  ["1.2.0", "1.9.3", true],
  ["1.2.0", "2.0.0", false],
  ["0.0.3", "0.0.4", false],
  ["0.0.0", "0.0.0", true],
  ["1.0.0-rc.1", "1.0.0", true],
])("%s can be replaced by %s: %s", (least, version, answer) => expect(isCompatible(least, version)).toBe(answer));
