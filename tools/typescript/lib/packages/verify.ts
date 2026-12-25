/**
 * Proves one published version in a clean workspace, and says what was found.
 *
 * A crate's workspace has nothing but the package, as Bazel fetches it from the registry, and a small program that links
 * it. Only that program's verdict makes a library's contracts reliable (Rattle's docs/THREAT_MODEL.md).
 *
 * An AnTT library needs no program. AnTT checks it and all that it mounts from their sources, in an empty cache, with
 * the `antt` of the pinned Rattle. Then Rattle takes it into a crate's logic, as a crate that uses it would.
 *
 * This runs a crate's tests, so it runs a stranger's code. Bazel's sandbox keeps it from the network and from
 * other folders, which is enough for packages from people you know and not for a public registry.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { read } from "./archive.ts";
import { anttFolder, layOut } from "./consumer.ts";
import { crateName, type Manifest, moduleName, packageName } from "./manifest.ts";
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
  /** AnTT's native extensions, whose answers a check of an AnTT library trusts. */
  extensions?: string[];
  unproved_modules: unknown;
  resolved: Record<string, string>;
  started: string;
  log_tail?: string;
  contracts_sha256?: string;
  interface_sha256?: string;
  verdict?: "proved" | "conditional" | "failed";
  seconds?: number;
}

const bazelrc = (index: string, cache: string) => `\
common --registry=${index} --registry=https://bcr.bazel.build
build --incompatible_strict_action_env
build --sandbox_default_allow_network=false
build --disk_cache=${cache}
common --remote_download_regex=.*[.](contracts|rti)$
build --show_result=0 --color=no --curses=no
test --test_output=errors
`;

const moduleFile = (rattle: string, module: string, version: string, rules: string) => `\
module(name = "maston_check")

bazel_dep(name = "rattle")
local_path_override(module_name = "rattle", path = "${rattle}")

bazel_dep(name = "maston.rules", version = "${rules}")
bazel_dep(name = "${module}", version = "${version}")
`;

const theoryBuildFile = (label: string, axioms: string) => `\
load("@maston.rules//:defs.bzl", "theories_logic")

theories_logic(
    name = "logic",
    axioms = ${axioms},
    theories = ["${label}"],
)
`;

const buildFile = (label: string, axioms: string, tested: boolean) => `\
load("@maston.rules//:defs.bzl", "rattle_binary"${tested ? ', "rattle_test"' : ""})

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

/** The maston packages below this one in `bazel mod graph`, each with the version that Bazel picked. */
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
        if (name.includes(".") && name !== "maston.rules" && version && version !== "_" && name !== module) found.set(packageName(name), version);
        visit(below);
      }
    }
  };
  visit(graph);
  return Object.fromEntries([...found].sort(([a], [b]) => (a < b ? -1 : 1)));
}

/** What `antt report` found: its verdict, the axioms that the library rests on, and the native extensions. */
export function reportOf(text: string): { verdict: string; axioms: string[]; extensions: string[] } {
  let data: unknown;
  try {
    data = JSON.parse(text);
  } catch {
    data = undefined;
  }
  const report = isObject(data) ? data : {};
  const trust = isObject(report["trust"]) ? report["trust"] : {};
  const names = (value: unknown) => (Array.isArray(value) ? value.filter((it) => typeof it === "string") : []);
  return {
    verdict: typeof report["verdict"] === "string" ? report["verdict"] : "",
    axioms: names(trust["assumed"]),
    extensions: names(trust["native_extensions"]),
  };
}

/** The `antt` that Bazel builds from the pinned Rattle. */
async function anttOf(bazel: (...words: string[]) => Promise<Ran>, jobs: number, folder: string): Promise<string> {
  const failed = (what: string, ran: Ran) => new PackagesError(`${what}: ${tail(ran.stderr, 5) || "Bazel gave no answer"}`);
  const query = await bazel("query", 'filter("antt_src//:antt$", deps(@rattle//antt:std))');
  const target = query.stdout.trim().split("\n")[0];
  if (query.code !== 0 || !target) throw failed("can't find Rattle's antt", query);
  const built = await bazel("build", `--jobs=${jobs}`, target);
  if (built.code !== 0) throw failed("can't build Rattle's antt", built);
  const files = await bazel("cquery", "--output=files", target);
  const file = files.stdout.trim().split("\n")[0];
  if (files.code !== 0 || !file) throw failed("can't find the antt that Bazel built", files);
  return resolve(folder, file);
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
  const client = new Client(registry);
  const archive = await client.download(module, version);
  const { manifest, files } = read(archive);
  const decoder = new TextDecoder();
  const isTheory = manifest.kind === "theory";
  const tested = !isTheory && [...files].some(([path, data]) => path.startsWith("src/") && TESTED.test(decoder.decode(data)));

  const declared = manifest.build["axioms"];
  const axioms = `[${(Array.isArray(declared) ? declared : []).map((a) => JSON.stringify(a)).join(", ")}]`;
  const folder = join(work, "check");
  rmSync(folder, { recursive: true, force: true });
  mkdirSync(join(folder, "src"), { recursive: true });
  const write = (path: string, text: string) => writeFileSync(join(folder, path), text);
  if (!isTheory) write("src/main.rt", "fn main() {}\n");
  const pinned = join(rattle, ".bazelversion");
  write(".bazelversion", isFile(pinned) ? readFileSync(pinned, "utf8") : "9.3.1\n");
  write(".bazelrc", bazelrc(client.forBazel(join(work, "index")), join(work, "disk-cache")));
  write("MODULE.bazel", moduleFile(rattle, module, version, manifest.rules));
  write("BUILD.bazel", isTheory ? theoryBuildFile(label, axioms) : buildFile(label, axioms, tested));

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

  const checkCrate = async (): Promise<void> => {
    // The steps go from the narrowest, so that a failure names what broke. Each reuses what the last one built.
    const steps: [string, string, string][] = [
      ["library", "build", label],
      ["linked", "build", "//:probe"],
    ];
    if (tested) steps.push(["tests", "test", "//:tests"]);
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
  };

  const checkTheory = async (): Promise<void> => {
    const antt = await anttOf(bazel, jobs, folder);
    const tree = join(work, "tree");
    rmSync(tree, { recursive: true, force: true });
    await layOut(client, await client.resolve(new Map([[name, version]])), tree, anttFolder(rattle));

    // The cache starts empty, so nothing is taken on trust from an earlier verification. The steps below share it: the
    // same `antt` filled it from the same files, and checking Mathlib a second time takes as long as the first.
    const cache = join(tree, "cache");
    mkdirSync(cache);
    const withAntt = async (...words: string[]) => {
      check();
      const result = await runner([...prefix, "env", `ANTT_CACHE_DIR=${cache}`, antt, ...words], tree);
      check();
      return result;
    };
    const project = join("theories", name);
    const result = await withAntt("report", "-j", String(jobs), project);
    const report = reportOf(result.stdout);
    record.axioms = report.axioms;
    record.extensions = report.extensions;
    const accepted = result.code === 0 && ["accepted", "accepted:with-axioms"].includes(report.verdict);
    record.steps["library"] = accepted ? "pass" : "fail";
    if (!accepted) {
      const words = await withAntt("check", "-j", String(jobs), project);
      const said = (words.stderr + words.stdout).split("\n").filter((line) => !/ 0 rejected, 0 with holes$|declaration\(s\) admitted, 0 not/.test(line));
      record.log_tail = tail(said.join("\n")) || `AnTT's verdict is ${report.verdict || "missing"}`;
      return;
    }
    const shown = await withAntt("interface", "-j", String(jobs), project, "interface");
    record.interface_sha256 = shown.code === 0 ? hashOf(join(tree, "interface")) : "";

    const crates = await bazel("build", `--jobs=${jobs}`, "//:logic");
    record.steps["crates"] = crates.code === 0 ? "pass" : "fail";
    if (crates.code !== 0) record.log_tail = tail(crates.stderr + crates.stdout);
  };

  try {
    if (isTheory) await checkTheory();
    else await checkCrate();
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
