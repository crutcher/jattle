// Try a second counted builder with the same generator. Then ask the
// ordinary generator about three nearby methods. All edits are in scratch.
import { cpSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { exportBatch, prepareProject } from "./workflow";
import { fail } from "./terms";

const root = process.env.EVAL_WORK ?? fail("set EVAL_WORK to an existing scratch directory");
const here = import.meta.dir, stage = mkdtempSync(join(root, "beyond-"));
function run(args: string[], expected?: RegExp) {
  const p = Bun.spawnSync(["nice", "-n", "19", "bun", "flatten.ts", ...args], { cwd: stage });
  const result = (p.stdout.toString() + p.stderr.toString()).trim();
  console.log(args[0], result.slice(0, 160));
  if (expected ? p.exitCode !== 1 || !expected.test(result) : !p.success) fail("unexpected result for " + args[0]);
}
try {
  prepareProject();
  for (const f of readdirSync(here)) if (f.endsWith(".ts") || ["antt-project.json", "base", "src"].includes(f))
    cpSync(join(here, f), join(stage, f), { recursive: true });
  const push = join(stage, "base/push.jl");
  const cubes = readFileSync(push, "utf8").replaceAll("squares", "cubes")
    .replaceAll("Squares", "Cubes").replace("i*i)", "(i*i)*i)")
    .replace("suc k * suc k % 2 ^ 64", "(suc k * suc k % 2 ^ 64) * suc k % 2 ^ 64");
  writeFileSync(push, cubes);
  writeFileSync(join(stage, "src/PushImage.antt"), exportBatch(stage, push));
  run(["cubes"]);

  // The comprehension reaches a helper with a local filename. Keep
  // the raw export in scratch. Nothing from these trials is installed.
  writeFileSync(join(stage, "src/BeyondImage.antt"), exportBatch(stage, "base/beyond.jl"));
  const index = join(stage, "src/Lib.antt");
  writeFileSync(index, readFileSync(index, "utf8") + "pub mod BeyondImage\n");
  const probe = (name: string, expected: RegExp) =>
    run([name, "Trial", "--image", "BeyondImage", "--source", "beyond.jl"], expected);
  probe("front", /term that the script can't write/);
  probe("hint", /Memory capacity/);
  probe("evens", /unknown read/);
} finally {
  rmSync(stage, { recursive: true, force: true });
}
