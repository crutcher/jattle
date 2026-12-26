// Build a separate project beside this run's standalone print.
import {mkdirSync, writeFileSync, readFileSync, readdirSync} from "node:fs"
import {resolve} from "node:path"

const work = process.env.EVAL_WORK!
const src = work + "/src/"
mkdirSync(src)
export const save = (n:string, s:string) => writeFileSync(src + n + ".antt", s)
const conf = JSON.parse(readFileSync("antt-project.json", "utf8"))
conf.mounts.julia = resolve(conf.mounts.julia)
writeFileSync(work + "/antt-project.json", JSON.stringify(conf))
for (const n of readdirSync("src")) {
  if (n.endsWith(".antt")) writeFileSync(src + n, readFileSync("src/" + n))
}
export const modules = readFileSync("src/Lib.antt", "utf8").trim().split("\n")
export function finish() {
  save("Lib", modules.join("\n") + "\n")
}
