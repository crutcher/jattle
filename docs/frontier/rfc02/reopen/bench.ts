// Measure command to formatted response. Do not count terminal painting.
// A goto to an exact cut selects the saved state without warming a page.
import { statSync } from "node:fs";
import { Recording } from "./file";
import { Walk } from "./walk";

const files = Bun.argv.slice(2);
if (!files.length) throw Error("bench.ts LONG.crash ...");
for (const file of files) {
  const start = performance.now(), tape = new Recording(file);
  try {
    const walk = new Walk(tape), { moves, stride } = tape.header;
    if (moves < 10_000_000 || !walk.display().includes("uncaught")) throw Error("Use a long failing run");
    const open = performance.now() - start;
    function time(line: string) {
      const before = performance.now();
      const response = walk.command(line);
      const ms = performance.now() - before;
      if (!response.startsWith("Move ") || !response.includes("long.jl")) throw Error("Expected the loop");
      return ms;
    }
    const first = time("back"), warm = [], cold = [];
    for (let i = 0; i < 100; i++) warm.push(time("back"));
    for (let i = 1; i <= 11; i++) {
      const cut = Math.floor((moves * i / 12) / stride) * stride;
      walk.command("goto " + cut);
      cold.push(time("back"));
      if (!(walk.move < cut)) throw Error("Did not move back");
    }
    function stats(ms: number[]) {
      ms.sort((a,b) => a-b);
      return [ms[Math.floor(ms.length/2)]!, ms.at(-1)!].map(v => Number(v.toFixed(3)));
    }
    console.log(JSON.stringify({ moves, stride, roots: tape.cuts.roots.length, bytes: statSync(file).size,
      graph: tape.cuts.w.byteLength, open_ms: Math.round(open), first_ms: Math.round(first),
      warm_median_max_ms: stats(warm), cold_median_max_ms: stats(cold) }));
  } finally { tape.close(); }
}
