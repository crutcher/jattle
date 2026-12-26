// maston-workspace.toml against the repository: every library is a package or says why not, and the pin is the
// one that docs/TOOLCHAIN.md gives.
import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { parse, RULES_VERSION } from "./manifest.ts";
import { Workspace } from "./workspace.ts";

const ROOT = resolve(import.meta.dir, "../../../..");
const FILE = join(ROOT, "maston-workspace.toml");

interface Listed {
  workspace: { rattle: string };
  members: Record<string, string>;
  unpublished: Record<string, string>;
}
const listed = Bun.TOML.parse(readFileSync(FILE, "utf8")) as Listed;

test("every library is published, or says why not", () => {
  const libraries = [...new Bun.Glob("**/BUILD.bazel").scanSync({ cwd: join(ROOT, "crates") })]
    .filter((file) => /^rattle_library\(/m.test(readFileSync(join(ROOT, "crates", file), "utf8")))
    .map((file) => join("crates", dirname(file)));
  const known = [...Object.values(listed.members), ...Object.keys(listed.unpublished)];
  expect(known.sort()).toEqual(libraries.sort());
  for (const reason of Object.values(listed.unpublished)) expect(reason.trim()).not.toBe("");
});

test("every member makes a package, after those that it needs", () => {
  const workspace = new Workspace(FILE);
  const order = workspace.inOrder();
  expect([...order].sort()).toEqual(Object.keys(listed.members).sort());
  order.forEach((crate, at) => {
    const { dependencies, testDependencies } = workspace.manifest(crate);
    for (const name of Object.keys({ ...dependencies, ...testDependencies }))
      expect(order.slice(0, at)).toContain(name.split("/")[1] ?? "");
  });
});

test("the pin is docs/TOOLCHAIN.md's", () => {
  const pin = /\b[0-9a-f]{40}\b/.exec(readFileSync(join(ROOT, "docs/TOOLCHAIN.md"), "utf8"));
  expect(listed.workspace.rattle).toBe(pin?.[0] ?? "");
  const rules = parse(readFileSync(join(import.meta.dir, "rules/maston.toml"), "utf8"));
  expect(rules.rattle).toBe(pin?.[0] ?? "");
  expect(rules.version).toBe(RULES_VERSION);
});
