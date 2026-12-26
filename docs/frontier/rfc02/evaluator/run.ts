// Run one answer or a sample, one fresh, single-threaded worker at a time.
import { existsSync, mkdirSync, readFileSync, writeFileSync, appendFileSync, statSync, unlinkSync } from "node:fs";
import { sample, own, cache, project, stamp, checkId, prepare } from "./prepare";
import { pack, marks } from "./pack";
import { answer, parse } from "./answer";
import { evaluate } from "./evaluate";
import { evaluator } from "./find";
import { compare, normalize, ids as checks } from "./nf";

const argv = process.argv.slice(2);
const all = argv.includes("--sample");
const ten = argv.includes("--ten");
const ids = ten ? checks : all ? sample.map(r => r[0]!) : argv.filter(x => !x.startsWith("--"));
if (!ids.length) throw Error("Expected an ID, --ten or --sample");
const base = process.env.EVAL_PACKED ?? own + "/marked";
const fresh = argv.includes("--pack");
const plain = argv.includes("--plain");
const part = Number(argv.find(x => x.startsWith("--part="))?.slice(7) ?? 900);
if (!Number.isInteger(part) || part < 1 || part > 900) throw Error("Expected 1 to 900 seconds per plain part");
const names = [...marks.keys()];
let disabled = 0;
for (const arg of argv.filter(a => a.startsWith("--off="))) {
  const index = names.indexOf(arg.slice(6));
  if (index < 0) throw Error("Choose from " + names.join(", "));
  disabled |= 1 << index;
}
const mode = process.env.EVAL_LABEL ?? (plain ? "plain" : "fast");
const dir = own + "/" + mode + (ten ? "-ten" : all ? "-sample" : "-runs");
const results = dir + "/rows.jsonl";
mkdirSync(dir, {recursive:true});
mkdirSync(base, {recursive:true});
const text = (name: string) => readFileSync(name, "utf8");
ids.forEach(checkId);
const missing = ids.filter(id => !existsSync(cache + "/" + id + ".core"));
for (let i = 0; i < missing.length; i += 7) prepare(missing.slice(i, i+7));
for (const id of ids) {
  const file = base + "/" + id;
  if (process.env.EVAL_PACKED) {
    if (!existsSync(file) || !existsSync(file+".json")) throw Error("Missing pack " + file);
    continue;
  }
  const newest = Math.max(...[import.meta.dir + "/pack.ts", cache+"/"+id+".core", cache+"/shared.core"]
    .map(path => statSync(path).mtimeMs));
  if (fresh || !existsSync(file) || !existsSync(file+".json") || newest > statSync(file).mtimeMs)
    pack(cache+"/"+id+".core", "many.Run"+id+".answer", file, cache+"/shared.core");
}
if (argv.includes("--pack-only")) process.exit(0);
const bin = evaluator();
function compute(file: string) {
  const checkpoint = dir + "/part-" + process.pid;
  let load_ns = 0, ns = 0, collections = 0, copied = 0, saved_ns = 0, peak_kib = 0;
  try {
    for (let parts = 1; ; parts++) {
      const args = plain ? ["--plain", "--part="+part, checkpoint] : ["--disable="+disabled];
      if (parts > 1) args.push("--resume");
      const {wire, over, ...r} = evaluate(bin, [file, ...args], 1200, ["taskset", "-c", process.env.EVAL_CPU ?? "0", "/usr/bin/time", "-f", "%M"]);
      peak_kib = Math.max(peak_kib, r.peak_kib);
      load_ns += r.load_ns;
      ns += r.ns;
      saved_ns += r.saved_ns;
      collections += r.collections;
      copied += r.copied;
      if (!over && plain) continue;
      if (!over) throw Error("No answer for "+file);
      return {wire, load_ns, ns, peak_kib, collections, copied, parts, saved_ns};
    }
  } finally {
    if (existsSync(checkpoint)) unlinkSync(checkpoint);
  }
}
function run(id: string) {
  const file = base + "/" + id;
  const {wire,...timing} = compute(file);
  writeFileSync(dir + "/" + id + ".wire", wire);
  const value = parse(wire, JSON.parse(text(file+".json")).ctors);
  const row = answer(project, id, value);
  const expected = sample.find(r => r[0] === id);
  const match = !expected ? undefined : row.verdict === expected[2] && row.moves === Number(expected[3]) && row.reason === expected[4];
  const nf = ten || argv.includes("--nf");
  if (nf) {
    const path = own + "/oracle/" + id + ".nf";
    mkdirSync(own + "/oracle", {recursive:true});
    if (!existsSync(path)) writeFileSync(path, normalize(project, id));
    compare(text(path), value);
  }
  return { ...row, match, nf, ...timing, us_move: timing.ns / row.moves / 1000 };
}
let start = 0;
if ((all || ten) && argv.includes("--resume") && existsSync(results)) {
  if (statSync(results).mtimeMs < statSync(stamp).mtimeMs) throw Error("Cannot resume: these rows are from another definition");
  for (const line of text(results).split("\n").filter(Boolean)) {
    const row = JSON.parse(line);
    if (row.id !== ids[start] || !row.match || !existsSync(dir+"/"+row.id+".wire"))
      throw Error("Cannot resume past "+row.id);
    start++;
  }
} else if (all || ten) writeFileSync(results, "");
for (const id of ids.slice(start)) {
  const r = run(id);
  if (all || ten) {
    appendFileSync(results, JSON.stringify(r)+"\n");
    console.log(id, r.match ? "match" : "FAIL", r.moves, (r.ns / 1e9).toFixed(3)+"s", r.us_move.toFixed(2)+"us/move", r.peak_kib+"KiB");
  } else console.log(JSON.stringify(r, null, 2));
  if (r.match === false) process.exitCode = 1;
}
