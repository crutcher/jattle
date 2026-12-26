// From the repository root, nice -n 19 bun docs/frontier/rfc02/own-lowering/check.ts
import { mkdirSync } from "node:fs";
import { inventory, run, work } from "./inventory";
import { plan } from "./plan";
import { execute, tests } from "./run";
import { table } from "./table";
import { stable } from "./control";
import { compare } from "./compare";

if (!work || !work.startsWith("/")) throw new Error("set EVAL_WORK to an absolute scratch directory");
mkdirSync(work,{recursive:true});
run(["bazel", "build", "//crates/verne/kernel:kernel_unproved", "//crates/verne/lower/driver:lower_driver_unproved"]);
const rows = inventory();
await Bun.write(work+"/rows.json",JSON.stringify(rows));
console.log(rows.length,"statements,",rows.filter(r=>!r.reason).length,"accepted");
const scores = await compare(rows);
const ok = stable();
if (!ok) console.log("World control failed. Comparing code only. No replacement sweep.");
const all = ok ? tests(rows,await plan(rows)) : [];
if (ok) {
    await Bun.write(work+"/cases.json",JSON.stringify(all));
    await execute(all);
}
await table(rows,all,scores,work+"/table.tsv");
