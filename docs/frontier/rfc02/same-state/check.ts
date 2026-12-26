// Check from scratch. Keep the standalone print and generated source in
// a fresh directory. No generated files are read back into this checkout.
import {mkdtempSync, writeFileSync} from "node:fs"
import {resolve} from "node:path"

const root = process.env.EVAL_WORK
if (!root) throw Error("Set EVAL_WORK to the directory for large temporary files.")
const work = mkdtempSync(resolve(root, "proof-"))
const checker = process.env.ANTT || "antt"
const flags = ["--no-cache", "-j", "2", "--process-memory", "4GiB"]
console.log("Checking in", work)
const printed = Bun.spawnSync([checker, "print", "--standalone", ...flags, "src/Roots.antt"],
  {stderr: "inherit", maxBuffer: 32 * 1024 * 1024})
if (!printed.success || !printed.stdout.length) throw Error("Unable to print the definition.")
writeFileSync(work + "/roots", printed.stdout)

function run(cmd: string[], cwd: string) {
  const result = Bun.spawnSync(cmd, {
    cwd, env: {...process.env, EVAL_WORK: work}, stdout: "inherit", stderr: "inherit"
  })
  if (!result.success) process.exit(result.exitCode || 1)
}
run(["bun", "gen/generate.ts"], process.cwd())
run([checker, "check", ...flags, "src"], work)
