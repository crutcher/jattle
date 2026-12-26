// Aggregate fresh worker measurements. Verify paired answers as raw trees,
// excluding just the last line (worker timing and collection counters).
import { readFileSync } from "node:fs";
import { own, sample } from "./prepare";
type Row = { id:string; moves:number; match:boolean; ns:number; load_ns:number; peak_kib:number };
const file = (name: string) => readFileSync(own + "/" + name, "utf8").trimEnd();
const wire = (name: string) => file(name+".wire").split("\n").slice(0,-1).join("\n");
const modes = process.argv.slice(2);
if (!modes.length) modes.push("plain-sample","fast-sample");
for (const mode of modes) {
  const rows: Row[] = file(mode + "/rows.jsonl").split("\n").map(line => JSON.parse(line));
  const sum = (f: (r:Row) => number) => rows.reduce((s,r) => s + f(r), 0);
  const ids = new Map(rows.map(r => [r.id,r]));
  for (const [id, , , moves] of sample) {
    const r = ids.get(id!);
    if (!r?.match || r.moves !== Number(moves)) throw Error(mode + " missing or wrong " + id);
    if (mode !== modes[0] && wire(mode+"/"+id) !== wire(modes[0]+"/"+id)) throw Error("tree mismatch " + id);
  }
  if (rows.length !== sample.length) throw Error("unexpected row count");
  const moves = sum(r=>r.moves);
  console.log(mode, rows.length, "matched,", moves, "moves");
  console.log("total load s",sum(r=>r.load_ns)/1e9, "total run s",sum(r=>r.ns)/1e9, "weighted µs",sum(r=>r.ns)/1e3/moves);
  function quantiles(label:string, f:(r:Row)=>number) {
    const sorted = [...rows].sort((a,b) => f(a)-f(b));
    const pair = (r:Row) => r.id+" "+f(r).toFixed(4);
    console.log(label,"median",pair(sorted[Math.floor(rows.length/2)]!), "worst",pair(sorted.at(-1)!));
  }
  quantiles("load ms",r=>r.load_ns/1e6);
  quantiles("run s",r=>r.ns/1e9);
  quantiles("run µs/move",r=>r.ns/1e3/r.moves);
  quantiles("peak MiB",r=>r.peak_kib/1024);
}
