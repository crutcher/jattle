import { describe, expect, test } from "bun:test";

import {
  buildBazel, compareVersions, crateName, manifest, ManifestError, moduleBazel, moduleName, packageName, parse, scopeOf,
  toToml,
} from "./manifest.ts";

const COMMIT = "a".repeat(40);

function text(pkg = "", tables = "", change: Record<string, string> = {}): string {
  const fields = { name: '"acme/thing"', version: '"1.2.3"', description: '"A thing"', license: '"MIT"', ...change };
  const body = Object.entries(fields).map(([k, v]) => `${k} = ${v}\n`).join("");
  return `[package]\n${body}${pkg}[toolchain]\nrattle = "${COMMIT}"\n${tables}`;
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
      `kind = "library"\n\n[toolchain]\nrattle = "${COMMIT}"\n\n[dependencies]\n"a/b" = "0.1.0"\n"a/z" = "1.0.0"\n\n` +
      `[test-dependencies]\n"a/c" = "0.2.0"\n\n[build]\naxioms = ["a.b", "c*"]\nlarge = false\nthreads = 2\nstd = false\n`,
  );
  expect(moduleBazel(m)).toBe(
    'module(name = "acme.thing", version = "1.0.0")\n\nbazel_dep(name = "rattle")\n' +
      'bazel_dep(name = "a.b", version = "0.1.0")\nbazel_dep(name = "a.c", version = "0.2.0")\n' +
      'bazel_dep(name = "a.z", version = "1.0.0")\n',
  );
  expect(buildBazel(m)).toBe(
    'load("@rattle//bazel:rules.bzl", "rattle_library")\n\nrattle_library(\n    name = "thing",\n' +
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
