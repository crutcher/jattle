/**
 * Proves one published version in a clean workspace, and says what was found.
 *
 * The workspace has nothing but the package, as Bazel fetches it from the registry, and a small program that links
 * it. Only that program's verdict makes a library's contracts reliable (Rattle's docs/THREAT_MODEL.md).
 *
 * This runs the package's tests, so it runs a stranger's code. Bazel's sandbox keeps it from the network and from
 * other folders, which is enough for packages from people you know and not for a public registry.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { read } from "./archive.ts";
import { crateName, moduleName, packageName } from "./manifest.ts";
import { Client, isObject, PackagesError } from "./registry.ts";

export interface Ran {
  code: number;
  stdout: string;
  stderr: string;
}

/** Runs one command in a folder. Bazel, and the `git` that says Rattle's commit, go through this. */
export type Run = (command: string[], cwd: string) => Promise<Ran>;

export const run: Run = async (command, cwd) => {
  const child = Bun.spawn(command, { cwd, stdin: "ignore", stdout: "pipe", stderr: "pipe" });
  const [stdout, stderr, code] = await Promise.all([
    new Response(child.stdout).text(),
    new Response(child.stderr).text(),
    child.exited,
  ]);
  return { code, stdout, stderr };
};

export interface Options {
  jobs?: number;
  cpus?: string;
  run?: Run;
  /** True once the user has asked to stop: what Bazel says after that is no verdict. */
  stopped?: () => boolean;
}

export interface VerificationRecord {
  package: string;
  version: string;
  archive_sha256: string;
  rattle: string;
  steps: Record<string, "pass" | "fail" | "none">;
  axioms: string[];
  unproved_modules: unknown;
  resolved: Record<string, string>;
  started: string;
  log_tail?: string;
  contracts_sha256?: string;
  interface_sha256?: string;
  verdict?: "proved" | "conditional" | "failed";
  seconds?: number;
}

const bazelrc = (registry: string, cache: string) => `\
common --registry=${registry}/bazel --registry=https://bcr.bazel.build
build --incompatible_strict_action_env
build --sandbox_default_allow_network=false
build --disk_cache=${cache}
build --show_result=0 --color=no --curses=no
test --test_output=errors
`;

const moduleFile = (rattle: string, module: string, version: string) => `\
module(name = "den_check")

bazel_dep(name = "rattle")
local_path_override(module_name = "rattle", path = "${rattle}")

bazel_dep(name = "${module}", version = "${version}")
`;

const buildFile = (label: string, axioms: string, tested: boolean) => `\
load("@rattle//bazel:rules.bzl", "rattle_binary"${tested ? ', "rattle_test"' : ""})

rattle_binary(
    name = "probe",
    axioms = ${axioms},
    deps = ["${label}", "@rattle//library/std"],
)
${
  tested
    ? `
rattle_test(
    name = "tests",
    crate = "${label}",
    axioms = ${axioms},
)
`
    : ""
}`;

const TESTED = /^\s*#\[test\]/m;
const PROGRESS = /^(\[[\d,]+ \/ [\d,]+\]|Loading:|Analyzing:|Computing|INFO: |$)/;

const sha256 = (data: Uint8Array) => createHash("sha256").update(data).digest("hex");

const isFile = (path: string) => existsSync(path) && statSync(path).isFile();

const hashOf = (path: string) => (isFile(path) ? sha256(readFileSync(path)) : "");

/** The end of a log, without Bazel's progress lines. */
export function tail(text: string, lines = 40): string {
  const all = text.split(/\r\n|\r|\n/);
  if (all.at(-1) === "") all.pop();
  return all
    .filter((line) => !PROGRESS.test(line))
    .slice(-lines)
    .join("\n");
}

/** The den packages below this one in `bazel mod graph`, each with the version that Bazel picked. */
export function resolved(graph: unknown, module: string): Record<string, string> {
  const found = new Map<string, string>();
  const visit = (node: unknown): void => {
    if (!isObject(node)) return;
    for (const list of [node["dependencies"], node["indirectDependencies"]]) {
      if (!Array.isArray(list)) continue;
      for (const below of list) {
        const key = isObject(below) && typeof below["key"] === "string" ? below["key"] : "";
        const at = key.indexOf("@");
        const name = at < 0 ? key : key.slice(0, at);
        const version = at < 0 ? "" : key.slice(at + 1);
        if (name.includes(".") && version && version !== "_" && name !== module) found.set(packageName(name), version);
        visit(below);
      }
    }
  };
  visit(graph);
  return Object.fromEntries([...found].sort(([a], [b]) => (a < b ? -1 : 1)));
}

export async function verify(
  registry: string,
  name: string,
  version: string,
  rattle: string,
  work: string,
  options: Options = {},
): Promise<VerificationRecord> {
  const { jobs = 6, cpus, stopped = () => false } = options;
  const runner = options.run ?? run;
  const module = moduleName(name);
  const crate = crateName(name);
  const label = `@${module}//:${crate}`;
  const archive = await new Client(registry).download(module, version);
  const { manifest, files } = read(archive);
  const decoder = new TextDecoder();
  const tested = [...files].some(([path, data]) => path.startsWith("src/") && TESTED.test(decoder.decode(data)));

  const declared = manifest.build["axioms"];
  const axioms = `[${(Array.isArray(declared) ? declared : []).map((a) => JSON.stringify(a)).join(", ")}]`;
  const folder = join(work, "check");
  rmSync(folder, { recursive: true, force: true });
  mkdirSync(join(folder, "src"), { recursive: true });
  const write = (path: string, text: string) => writeFileSync(join(folder, path), text);
  write("src/main.rt", "fn main() {}\n");
  const pinned = join(rattle, ".bazelversion");
  write(".bazelversion", isFile(pinned) ? readFileSync(pinned, "utf8") : "9.3.1\n");
  write(".bazelrc", bazelrc(registry, join(work, "disk-cache")));
  write("MODULE.bazel", moduleFile(rattle, module, version));
  write("BUILD.bazel", buildFile(label, axioms, tested));

  const prefix = ["nice", "-n", "19", ...(cpus ? ["taskset", "-c", cpus] : [])];
  const check = () => {
    if (stopped()) throw new PackagesError("interrupted");
  };
  const bazel = async (...words: string[]) => {
    check();
    const result = await runner([...prefix, "bazel", ...words], folder);
    check();
    return result;
  };

  const head = await runner(["git", "-C", rattle, "rev-parse", "HEAD"], folder);
  const commit = head.stdout.trim();
  const started = Date.now();
  const record: VerificationRecord = {
    package: name,
    version,
    archive_sha256: sha256(archive),
    rattle: commit,
    steps: {},
    axioms: [],
    unproved_modules: manifest.build["unproved"] ?? [],
    resolved: {},
    started: new Date(started).toISOString().replace(/\.\d+Z$/, "Z"),
  };

  // The steps go from the narrowest, so that a failure names what broke. Each reuses what the last one built.
  const steps: [string, string, string][] = [
    ["library", "build", label],
    ["linked", "build", "//:probe"],
  ];
  if (tested) steps.push(["tests", "test", "//:tests"]);
  try {
    for (const [step, verb, target] of steps) {
      const result = await bazel(verb, `--jobs=${jobs}`, target);
      record.steps[step] = result.code === 0 ? "pass" : "fail";
      if (result.code !== 0) {
        record.log_tail = tail(result.stderr + result.stdout);
        break;
      }
    }
    if (!tested) record.steps["tests"] = "none";

    const built = join(folder, "bazel-bin");
    const listed = join(built, "probe.verdict.axioms");
    if (isFile(listed)) {
      record.axioms = readFileSync(listed, "utf8")
        .split(/\r\n|\r|\n/)
        .filter((line) => line.trim());
    }
    const outputs = join(built, "external", `${module}+`);
    record.contracts_sha256 = hashOf(join(outputs, `${crate}.contracts`));
    record.interface_sha256 = hashOf(join(outputs, `${crate}.rti`));

    const graph = await bazel("mod", "graph", "--output=json");
    if (graph.code === 0) record.resolved = resolved(JSON.parse(graph.stdout), module);
  } finally {
    // A server that taskset started keeps its cap, and later builds in this workspace would get it.
    try {
      await runner([...prefix, "bazel", "shutdown"], folder);
    } catch {
      // Then Bazel couldn't be started at all, and the error that says so is already on its way.
    }
  }

  if (Object.values(record.steps).includes("fail") || record.rattle !== manifest.rattle) {
    record.verdict = "failed";
    if (record.rattle !== manifest.rattle) {
      record.log_tail ??= `the package is for Rattle ${manifest.rattle}, and this checkout is ${commit}`;
    }
  } else {
    const unproved = record.unproved_modules;
    const open = record.axioms.length > 0 || (Array.isArray(unproved) && unproved.length > 0);
    record.verdict = open ? "conditional" : "proved";
  }
  record.seconds = Math.round((Date.now() - started) / 100) / 10;
  return record;
}
