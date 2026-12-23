import { afterAll, beforeAll, beforeEach, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { sha256, write } from "./archive.ts";
import { buildBazel, generated, manifest, moduleBazel, toToml } from "./manifest.ts";
import { reportOf, resolved, type Run, tail, verify } from "./verify.ts";

const COMMIT = "a".repeat(40);

function archiveOf(tests: boolean, build: Record<string, string[]> = {}): Uint8Array {
  const m = manifest({ name: "acme/thing", version: "0.1.0", description: "A thing", license: "MIT", rattle: COMMIT, build });
  const files = {
    "maston.toml": toToml(m),
    "MODULE.bazel": moduleBazel(m),
    "BUILD.bazel": buildBazel(m),
    "src/lib.rt": tests ? "#[test]\nfn t() {}\n" : "fn f() {}\n",
  };
  return write(new Map(Object.entries(files).map(([name, text]) => [name, new TextEncoder().encode(text)])));
}

let served: Uint8Array;
let server: ReturnType<typeof Bun.serve>;
let url = "";
let temp = "";

beforeAll(() => {
  server = Bun.serve({
    port: 0,
    hostname: "127.0.0.1",
    fetch(request) {
      const { pathname } = new URL(request.url);
      if (pathname === "/dl/acme.thing/0.1.0.tar.gz") return new Response(new Uint8Array(served));
      if (pathname === "/api/v1/packages/acme/thing") return Response.json({ versions: [{ version: "0.1.0" }] });
      return new Response("", { status: 404 });
    },
  });
  url = `http://127.0.0.1:${server.port}`;
});
afterAll(() => void server.stop(true));
beforeEach(() => {
  if (temp) rmSync(temp, { recursive: true, force: true });
  temp = mkdtempSync(join(tmpdir(), "verify-"));
  mkdirSync(join(temp, "rattle"));
});
afterAll(() => rmSync(temp, { recursive: true, force: true }));

/** A Bazel that writes what a build would, and fails the targets named. */
function fake(commands: string[][], failing: string[] = [], head = COMMIT): Run {
  return async (command, cwd) => {
    commands.push(command);
    const done = (code: number, stdout = "", stderr = "") => ({ code, stdout, stderr });
    if (command[0] === "git") return done(0, `${head}\n`);
    if (command.includes("graph")) {
      const below = { key: "acme.nat@0.2.0", dependencies: [{ key: "rules_cc@1.0.0" }] };
      return done(0, JSON.stringify({ dependencies: [{ key: "acme.thing@0.1.0", dependencies: [below] }] }));
    }
    if (failing.some((target) => command.includes(target))) return done(1, "", "Loading: x\nERROR: broken\nINFO: y\n");
    if (command.includes("//:probe")) {
      const outputs = join(cwd, "bazel-bin/external/acme.thing+");
      mkdirSync(outputs, { recursive: true });
      writeFileSync(join(outputs, "thing.contracts"), "c");
      writeFileSync(join(cwd, "bazel-bin/probe.verdict.axioms"), "");
    }
    return done(0);
  };
}

const run = (runner: Run, options = {}) =>
  verify(url, "acme/thing", "0.1.0", join(temp, "rattle"), join(temp, "work"), { run: runner, ...options });

test("a proved package: the steps in order, under nice and taskset, and then a shutdown", async () => {
  served = archiveOf(true);
  const commands: string[][] = [];
  const record = await run(fake(commands), { jobs: 3, cpus: "0-3" });
  const prefix = ["nice", "-n", "19", "taskset", "-c", "0-3", "bazel"];
  expect(commands.slice(1)).toEqual([
    [...prefix, "build", "--jobs=3", "@acme.thing//:thing"],
    [...prefix, "build", "--jobs=3", "//:probe"],
    [...prefix, "test", "--jobs=3", "//:tests"],
    [...prefix, "mod", "graph", "--output=json"],
    [...prefix, "shutdown"],
  ]);
  expect(Object.keys(record)).toEqual([
    "package", "version", "archive_sha256", "rattle", "steps", "axioms", "unproved_modules", "resolved", "started",
    "contracts_sha256", "interface_sha256", "verdict", "seconds",
  ]);
  expect(record).toMatchObject({
    package: "acme/thing",
    archive_sha256: sha256(served),
    steps: { library: "pass", linked: "pass", tests: "pass" },
    verdict: "proved",
    resolved: { "acme/nat": "0.2.0" },
    contracts_sha256: sha256(new TextEncoder().encode("c")),
    interface_sha256: "",
  });
  expect(record.started).toMatch(/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
  const workspace = join(temp, "work/check");
  expect(readFileSync(join(workspace, ".bazelrc"), "utf8")).toContain(`--disk_cache=${join(temp, "work/disk-cache")}\n`);
  expect(readFileSync(join(workspace, "BUILD.bazel"), "utf8")).toContain('"rattle_test"');
  expect(readFileSync(join(workspace, ".bazelversion"), "utf8")).toBe("9.3.1\n");
});

test("a failed step stops the rest, and axioms make a verdict conditional", async () => {
  served = archiveOf(false, { axioms: ["A.b", "C.d"] });
  const commands: string[][] = [];
  const failed = await run(fake(commands, ["@acme.thing//:thing"]));
  expect(failed.steps).toEqual({ library: "fail", tests: "none" });
  expect(failed).toMatchObject({ verdict: "failed", log_tail: "ERROR: broken" });
  expect(commands.some((c) => c.includes("//:probe"))).toBe(false);
  expect(commands.at(-1)).toEqual(["nice", "-n", "19", "bazel", "shutdown"]);
  const build = readFileSync(join(temp, "work/check/BUILD.bazel"), "utf8");
  expect(build).toContain('axioms = ["A.b", "C.d"],');
  expect(build).not.toContain("rattle_test");

  served = archiveOf(false, { unproved: ["m"] });
  expect((await run(fake([]))).verdict).toBe("conditional");
});

test("another commit of Rattle fails the package", async () => {
  served = archiveOf(false);
  const record = await run(fake([], [], "b".repeat(40)));
  expect(record.verdict).toBe("failed");
  expect(record.log_tail).toBe(`the package is for Rattle ${COMMIT}, and this checkout is ${"b".repeat(40)}`);
});

test("being stopped gives no record, and still shuts Bazel down", async () => {
  served = archiveOf(false);
  const commands: string[][] = [];
  let stopped = false;
  const inner = fake(commands);
  const runner: Run = async (command, cwd) => {
    stopped ||= command.includes("build");
    return inner(command, cwd);
  };
  await expect(run(runner, { stopped: () => stopped })).rejects.toThrow("interrupted");
  expect(commands.at(-1)).toContain("shutdown");
});

test("the end of a log, and the packages in a graph", () => {
  expect(tail("[1 / 2] x\nComputing\na\n\nINFO: b\nc\n", 1)).toBe("c");
  const graph = { indirectDependencies: [{ key: "b.y@1.0.0" }, { key: "a.x@_" }], dependencies: [{ key: "a.x@2.0.0" }] };
  expect(Object.keys(resolved(graph, "a.z"))).toEqual(["a/x", "b/y"]);
});

// AnTT libraries.

const REPORT = { verdict: "accepted", trust: { assumed: [] as string[], native_extensions: ["nat"] } };

/** An `antt` and a Bazel: `report` says this, `interface` writes its file, and the targets named fail. */
function antt(commands: string[][], report: object, failing: string[] = []): Run {
  const bazel = fake(commands, failing);
  return async (command, cwd) => {
    const done = (code: number, stdout = "", stderr = "") => ({ code, stdout, stderr });
    const at = command.indexOf("env");
    if (at >= 0) {
      commands.push(command);
      const word = command[at + 3]!;
      if (word === "report") return done(0, JSON.stringify(report));
      if (word === "check") return done(1, "src/A.antt: 3 declaration(s) admitted, 0 rejected, 0 with holes\nsrc/Lib.antt: 0 declaration(s) admitted, 0 rejected, 1 with holes (1 hole)\nerror: no proof\n");
      writeFileSync(join(cwd, "interface"), "i");
      return done(0);
    }
    if (command.includes("query")) return done(0, "@@antt_src//:antt\n");
    if (command.includes("cquery")) return done(0, "bazel-out/antt\n");
    return bazel(command, cwd);
  };
}

async function verifySix(runner: Run, axioms: string[] = []) {
  const m = manifest({
    name: "acme/thing", version: "0.1.0", description: "A thing", license: "MIT", rattle: COMMIT,
    kind: "theory", antt: ["std"], build: { axioms },
  });
  const files = [...generated(m), ["maston.toml", toToml(m)], ["src/Lib.antt", "-- l\n"]] as [string, string][];
  served = write(new Map(files.map(([name, text]) => [name, new TextEncoder().encode(text)])));
  mkdirSync(join(temp, "rattle/antt/lib"), { recursive: true });
  return run(runner);
}

test("a proved theory: AnTT in empty caches, then a crate's logic", async () => {
  const commands: string[][] = [];
  const record = await verifySix(antt(commands, REPORT));
  expect(record).toMatchObject({
    steps: { library: "pass", crates: "pass" },
    axioms: [],
    extensions: ["nat"],
    verdict: "proved",
    interface_sha256: sha256(new TextEncoder().encode("i")),
  });
  expect(record.contracts_sha256).toBeUndefined();
  const ran = commands.filter((c) => c.includes("env"));
  const tree = join(temp, "work/tree");
  const program = join(temp, "work/check/bazel-out/antt");
  expect(ran.map((c) => c.slice(c.indexOf("env") + 1))).toEqual([
    [`ANTT_CACHE_DIR=${tree}/cache`, program, "report", "-j", "6", "theories/acme/thing"],
    [`ANTT_CACHE_DIR=${tree}/cache-of-interface`, program, "interface", "theories/acme/thing", "interface"],
  ]);
  expect(readFileSync(join(tree, "theories/acme/thing/src/Lib.antt"), "utf8")).toBe("-- l\n");
  const build = readFileSync(join(temp, "work/check/BUILD.bazel"), "utf8");
  expect(build).toContain('load("@maston.rules//:defs.bzl", "theories_logic")');
  expect(build).toContain('axioms = [],\n    theories = ["@acme.thing//:thing"],');
  expect(readFileSync(join(temp, "work/check/MODULE.bazel"), "utf8")).toContain('bazel_dep(name = "maston.rules", version = "0.1.0")');
  expect(commands.some((c) => c.includes("//:logic"))).toBe(true);
  expect(commands.at(-1)).toContain("shutdown");
});

test("a theory with axioms is conditional", async () => {
  const commands: string[][] = [];
  const report = { verdict: "accepted:with-axioms", trust: { assumed: ["Prim.Axiom.lem"] } };
  const record = await verifySix(antt(commands, report), ["Prim.Axiom.lem"]);
  expect(record).toMatchObject({ verdict: "conditional", axioms: ["Prim.Axiom.lem"], extensions: [] });
  expect(readFileSync(join(temp, "work/check/BUILD.bazel"), "utf8")).toContain('axioms = ["Prim.Axiom.lem"],');
});

test("a theory that AnTT refuses fails, with what it says", async () => {
  const commands: string[][] = [];
  const record = await verifySix(antt(commands, { verdict: "rejected" }));
  expect(record).toMatchObject({ steps: { library: "fail" }, verdict: "failed", log_tail: "src/Lib.antt: 0 declaration(s) admitted, 0 rejected, 1 with holes (1 hole)\nerror: no proof" });
  expect(commands.some((c) => c.includes("//:logic"))).toBe(false);
});

test("a theory that Rattle's build doesn't take fails, with the log", async () => {
  const record = await verifySix(antt([], REPORT, ["//:logic"]));
  expect(record).toMatchObject({ steps: { library: "pass", crates: "fail" }, verdict: "failed", log_tail: "ERROR: broken" });
});

test("what `antt report` found", () => {
  const trust = { assumed: ["a.b", 1], native_extensions: ["nat"] };
  expect(reportOf(JSON.stringify({ verdict: "accepted", trust }))).toEqual({
    verdict: "accepted", axioms: ["a.b"], extensions: ["nat"],
  });
  for (const text of ["", "nonsense", "[]", '{"verdict": 1, "trust": 2}']) {
    expect(reportOf(text)).toEqual({ verdict: "", axioms: [], extensions: [] });
  }
});

test("a crate's probe is built by maston.rules", async () => {
  served = archiveOf(true);
  await run(fake([]));
  expect(readFileSync(join(temp, "work/check/BUILD.bazel"), "utf8")).toContain(
    'load("@maston.rules//:defs.bzl", "rattle_binary", "rattle_test")',
  );
  expect(readFileSync(join(temp, "work/check/MODULE.bazel"), "utf8")).toContain('bazel_dep(name = "maston.rules", version = "0.1.0")');
});
