// A private snapshot of a few programs, for work on the evaluator itself (run.ts). To count many, use count.ts.
import { writeFileSync, readFileSync, existsSync, mkdirSync, cpSync, rmSync } from "node:fs";
import { homedir } from "node:os";
import { resolve } from "node:path";
import { print } from "./core";
import { checksum } from "./definition";
import * as find from "./find";

if (!process.env.EVAL_SAMPLE) throw Error("Set EVAL_SAMPLE to a folder with project/, such as the work/ that count.ts --keep leaves");
const source = resolve(process.env.EVAL_SAMPLE);
export const own = resolve(process.env.EVAL_WORK ?? (process.env.XDG_CACHE_HOME ?? homedir() + "/.cache") + "/verne-evaluator/run");
export const cache = own + "/core", project = own + "/project";
export const antt = find.antt();
// id, name, verdict, moves, reason: what each program should give. Without the file nothing is compared.
export const sample = !existsSync(source + "/sample.tsv") ? [] : readFileSync(source + "/sample.tsv", "utf8")
  .replace(/\n+$/, "").split("\n").map(x => x.split("\t"));
// What was copied, printed and packed from another definition is made anew
export const stamp = own + "/source.txt";
const now = source + "\ndefinition " + checksum(source + "/project/julia/src"), before = existsSync(stamp) ? readFileSync(stamp, "utf8") : "";
if (before && before !== now) {
  console.log(own + " was for " + before.replace("\n", ", ") + ". It's made anew for " + now.replace("\n", ", "));
  for (const made of ["project", "core", "marked", "oracle"]) rmSync(own + "/" + made, { recursive: true, force: true });
}
mkdirSync(cache, { recursive: true });
if (!existsSync(project)) {
  cpSync(source + "/project", project, { recursive: true });
  const file = project + "/antt-project.json";
  const config = JSON.parse(readFileSync(file, "utf8"));
  config.mounts.julia = project + "/julia";
  writeFileSync(file, JSON.stringify(config));
}
if (before !== now) writeFileSync(stamp, now);

export function checkId(id: string) {
  if (!/^\w+$/.test(id) || !existsSync(project + "/src/Run" + id + ".antt"))
    throw Error("No runner for " + id);
}

export function prepare(ids: string[]) {
  ids.forEach(checkId);
  return { ids: ids.join(","), ...print(antt, project, cache, ids.map(id => ({ id, image: id, term: "answer" }))) };
}

if (import.meta.main) {
  const ids = process.argv.slice(2);
  if (ids[0] === "all") {
    for (let i = 0; i < sample.length; i += 7) console.log(prepare(sample.slice(i,i+7).map(r => r[0]!)));
  } else if (ids.length) console.log(prepare(ids));
  else throw Error("Pass all or one or more IDs");
}
