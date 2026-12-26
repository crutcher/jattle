// Export in scratch space. Regenerate against a copy with the requested
// outputs absent. Publish the checked files together, then check the crate.
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { jobs, roots } from "./catalog";
import { fail } from "./terms";

const here = import.meta.dir, crate = resolve(here, "../plain-rattle");
const julia = [process.env.JULIA || process.env.HOME + "/.local/opt/julia-1.14.0-rc1/bin/julia",
  "-O1", "--startup-file=no", "--threads=1", "-C", "x86-64"];
const limits = ["-j", "2", "--process-memory", "4GiB"];
const read = (path: string) => readFileSync(path, "utf8");
function run(dir: string, command: string[], check = false) {
  const child = Bun.spawnSync(["nice", "-n", "19", ...command], {
    cwd: dir, env: { ...process.env, CHECK: check ? "1" : "" },
  });
  const out = child.stdout.toString(), err = child.stderr.toString();
  if (!child.success) {
    if (process.env.TRACE) console.error(out, err);
    const lines = (err + out).split("\n");
    const detail = lines.find(l => /error:|: [A-Z]\w+: |refused/i.test(l)) ?? lines.find(Boolean);
    if (command[0] === "bazel") fail("Rattle build failed. Set TRACE=1 for the compiler and proof diagnostics.");
    fail(detail ?? command[0] + " stopped before completing");
  }
  return out + err;
}

export function prepareProject() {
  run(here, ["./antt.sh", "--version"]);
}

export function exportBatch(stage: string, root: string) {
  const result = run(here, [...julia, "../definition/tools/export.jl", "--batch", root, stage]);
  if (!/\b0 programs left out\b/.test(result)) fail("the exporter skipped a probe in " + root);
  const name = root.split("/").pop()!.split(".")[0]!.split("_").map(s => s[0]!.toUpperCase() + s.slice(1)).join("");
  return read(stage + "/" + name + "Image.antt");
}

function exportImage(stage: string, image: string) {
  const begin = performance.now();
  // The exporter puts its own local filename in two comments.
  const code = exportBatch(stage, roots[image]!).replace(/^(-- .*detours.*? |.*?-- .*detours.*? )~?\/[^ ]*\/definition\/tools\/export\.jl/gm, "$1definition/tools/export.jl");
  if (code.includes(here.split("/docs/")[0]! + "/docs/")) fail("unexpected local path in " + image);
  writeFileSync(stage + "/src/" + image + ".antt", code);
  console.log(image, code.trimEnd().split("\n").length, "lines,", seconds(begin));
}
const seconds = (begin: number) => ((performance.now() - begin) / 1000).toFixed(1) + " s";

export function workflow(args: string[]) {
  const [mode, name] = args;
  const all = mode === "--all", base = mode === "--base", growth = mode === "--growth";
  if (all || base || growth ? args.length !== 1 : args.length !== 2 || !Object.hasOwn(jobs, name!))
    fail("use --all, --base, --growth or --build followed by one name from catalog.ts");
  const selected = (all ? Object.keys(jobs) :
    growth ? Object.keys(jobs).filter(k => jobs[k]!.proof) :
    jobs[name!]?.image === "PushImage" ? Object.keys(jobs).filter(k => jobs[k]!.image === "PushImage") :
    base ? Object.keys(jobs).filter(k => jobs[k]!.image === "BaseImage") : [name!]);
  const images = [...new Set(selected.map(k => jobs[k]!.image ?? "ProgramsImage"))];
  const outputs = [...images, ...selected.map(k => jobs[k]!.module)].map(m => m + ".antt");
  const work = process.env.EVAL_WORK;
  if (!work) fail("set EVAL_WORK to an existing scratch directory");
  const stage = mkdtempSync(join(work, "flatten-"));
  const saved = new Map<string, string | undefined>();
  function remember(path: string) {
    if (!saved.has(path)) saved.set(path, existsSync(path) ? read(path) : undefined);
  }
  try {
    prepareProject();
    mkdirSync(stage + "/src");
    mkdirSync(stage + "/base");
    for (const f of readdirSync(here + "/base")) if (f.endsWith(".jl"))
      copyFileSync(join(here, "base", f), join(stage, "base", f));
    for (const f of readdirSync(here)) if (f.endsWith(".ts") || f === "antt-project.json")
      copyFileSync(join(here, f), join(stage, f));
    for (const f of readdirSync(here + "/src")) if (f.endsWith(".antt") && !outputs.includes(f))
      copyFileSync(join(here, "src", f), join(stage, "src", f));
    for (const image of images) exportImage(stage, image);
    const index = stage + "/src/Lib.antt";
    for (const image of images) if (!read(index).includes(`pub mod ${image}\n`))
      writeFileSync(index, read(index) + `pub mod ${image}\n`);
    for (const k of selected) {
      const result = run(stage, ["bun", "flatten.ts", k]);
      console.log(result.trim());
    }
    const begin = performance.now();
    const antt = process.env.ANTT || process.env.HOME + "/.local/share/rattle-toolchains/3237c149/antt";
    const result = run(stage, [antt, "check", "--no-cache", ...limits, "src"]);
    console.log(result.split("\n").find(l => l.includes("library checked together")) ?? "AnTT checked src in " + seconds(begin));
    if (images.includes("BaseImage")) console.log(run(here, [...julia, "base/check.jl"]).trim());
    for (const f of [...outputs, "Lib.antt"]) {
      const path = join(here, "src", f), next = join(stage, "src", f);
      remember(path);
      const old = saved.get(path);
      if (old === read(next)) continue;
      if (old && f !== "Lib.antt" && !old.startsWith("-- Written by flatten.ts") && !old.startsWith("-- Small programs"))
        fail("refusing to replace handwritten " + f);
      copyFileSync(next, path);
    }
    if (selected.some(k => jobs[k]!.compile)) {
      const modules = Object.values(jobs).filter(j => j.compile).map(j => j.module);
      for (const file of [...modules.map(m => "specs/" + m + ".antt"), "specs/Lib.antt", "src/lib.rt",
        "proofs/Invariants.antt", "proofs/Lib.antt"]) remember(join(crate, file));
      const command = ["bun", "tools/generate.ts", ...modules];
      const start = performance.now();
      run(crate, command);
      run(crate, command, true);
      run(crate, ["bazel", "build", "--jobs=2", ":plain_rattle", "//docs/frontier/rfc02/plain-rattle/bench:calls"]);
      console.log("Rattle checked and built", modules.join(", "), "in", seconds(start));
    } else if (!base && !growth) {
      const j = jobs[name!]!;
      const reason = j.cuts || j.calls ? "the proof needs a callee result or a continuation"
        : j.compact ? "the compiler does not lower compact Base word operations"
        : read(join(stage, "src", j.module + ".antt")).includes("pub launched") ? "the selection has compile turned off"
        : "the compiler handles only words and ordinary returns";
      console.log("No compiled function for " + name + " because " + reason + ".");
    }
  } catch (e) {
    for (const [path, old] of saved) {
      if (old === undefined) rmSync(path, { force: true });
      else if (!existsSync(path) || read(path) !== old) writeFileSync(path, old);
    }
    throw e;
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
}
