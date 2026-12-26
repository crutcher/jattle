import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { tmpdir } from "node:os";
import { antt, julia, project } from "../evaluator/find";

export const here = import.meta.dir, root = resolve(here, "../../../..");
const scratch = process.env.EVAL_WORK || tmpdir();
export const work = mkdtempSync(resolve(scratch, "seven-"));
export const read = (path: string) => readFileSync(path, "utf8");
export const write = (path: string, data: string) => writeFileSync(path, data);
export const rc1 = [julia(), "-O1", "--startup-file=no", "--threads=1"];
export const checker = [antt(), "check", "-j", "2", "--process-memory", "4GiB"];
export const normal = [antt(), "nf", "--whole", "-j", "1", "--process-memory", "3GiB"];

export function run(args: string[], cwd = work, input = "", allowFailure = false) {
  const child = Bun.spawnSync(args, { cwd, env: { ...process.env, TMPDIR: work },
    stdin: Buffer.from(input), stdout: "pipe", stderr: "pipe", maxBuffer: 64 * 1024 * 1024 });
  const out = child.stdout.toString(), err = child.stderr.toString();
  if (!child.success && !allowFailure)
    throw Error(args.join(" ") + "\n" + (err + out).slice(0, 1800));
  return { out, err, status: child.exitCode, ok: child.success };
}

export function check(dir: string) {
  const result = run([...checker, "--no-cache", "src"], dir);
  write(dir + "/check.log", result.out + result.err);
  for (const line of (result.out + result.err).split("\n"))
    if (line.match(/warning:/) && !line.includes("/julia/")) console.error(line);
}

export function init(dir: string, name: string, modules: string[], mounts: Record<string, string>) {
  mkdirSync(dir + "/src", { recursive: true });
  write(dir + "/antt-project.json", project(name, mounts));
  write(dir + "/src/Lib.antt", modules.map(m => "pub mod " + m + "\n").join(""));
}

// Keep probes short and cap resident memory on the shared machine.
export function probe(args: string[], input = "") {
  const limited = ["timeout", "90", ...args];
  const cap = process.env.EVAL_WORK ? [root + "/tools/shell/probe.sh", "nice", "-n", "19"] : [];
  return run([...cap, ...limited], work, input, true);
}

// On the desk the kit supplies the standard interfaces. This compiles the
// checkout's unedited CLI and both evaluators without rechecking proofs.
// A normal checkout can use the Bazel target or point VERNE at its binary.
export function verne(): string {
  if (process.env.VERNE) return resolve(process.env.VERNE);
  const kit = process.env.RATTLE_KIT ?? "";
  const target = "crates/verne/cli/verne";
  if (!kit || !existsSync(kit + "/lib/std.rti")) {
    run(["bazel", "build", "--jobs=1", "//" + target + ":verne"], root);
    return root + "/bazel-bin/" + target + "/verne";
  }
  const compiler = resolve(JSON.parse(project("kit")).mounts.std, "../../rattle/build/rattle");
  const std = "core,os,access,heap,global,alloc,std", links: string[] = [];
  let deps = "";
  function link(name: string, path: string) {
    links.push(name + "=" + path + deps);
    deps += "," + name;
  }
  for (const name of [...std.split(","), "facts", "show", "nat"]) link(name, kit + "/lib/" + name + ".rti");
  for (const group of ["util/utf8", "util/unicode", "util/normalize",
    ..."semantics base lexer syntax ast types dispatch ir xir eval lower cli".split(" ").map(c => "verne/" + c)])
    link(group.split("/")[1]!, root + "/crates/" + group + "/src/lib.rt");
  link("verne", root + "/" + target + "/src/main.rt");
  console.log("Compiling main's CLI with the desk kit, without proof checks");
  run([compiler, "build", "--unproved", "--threads", "1", "-O3", "--crate-name", "verne",
    "--output", work + "/verne", "--library-crates", std, ...links]);
  return work + "/verne";
}
