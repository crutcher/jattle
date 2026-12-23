import { afterAll, beforeAll, beforeEach, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { sha256, write } from "./archive.ts";
import { buildBazel, manifest, moduleBazel, toToml } from "./manifest.ts";
import { resolved, type Run, tail, verify } from "./verify.ts";

const COMMIT = "a".repeat(40);

function archiveOf(tests: boolean, build: Record<string, string[]> = {}): Uint8Array {
  const m = manifest({ name: "acme/thing", version: "0.1.0", description: "A thing", license: "MIT", rattle: COMMIT, build });
  const files = {
    "den.toml": toToml(m),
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
    fetch: (request) =>
      new URL(request.url).pathname === "/dl/acme.thing/0.1.0.tar.gz" ? new Response(new Uint8Array(served)) : new Response("", { status: 404 }),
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
