// Timings exclude the TypeScript importer, input stream and formatting.
// Use the memory probe in the README for the optional footprint test.
import { strict as assert } from "node:assert";
import { join } from "node:path";
import { binary, build, run } from "./count";
import { lower, pack } from "./lower";

function median(a: number[]) {
  return a.sort((x,y) => x-y)[Math.floor(a.length / 2)]!;
}

function measure(name: string, bytes: Uint8Array, want: string) {
  const times: number[] = [], loads: number[] = [];
  let count = 0;
  for (let i = 0; i < 9; i++) {
    const r = run(bytes, 10000000);
    assert.equal(r.reason, "over");
    assert.equal(r.result, want);
    if (count) assert.equal(r.moves, count);
    count = r.moves;
    times.push(r.ns / count);
    loads.push(r.load);
  }
  console.log(name, "bytes", bytes.length, "load_ns", median(loads),
    "moves", count, "median_ns/move", median(times).toFixed(1),
    "range", Math.min(...times).toFixed(1), Math.max(...times).toFixed(1));
}

function footprint(name: string, bytes: Uint8Array, budget: number) {
  const sizes: number[] = [];
  let line = "";
  for (let i = 0; i < 3; i++) {
    const p = Bun.spawnSync(["nice", "-n", "19", "/usr/bin/time", "-f", "%M", binary, String(budget)], { stdin: bytes });
    line = p.stdout.toString().trim();
    assert(p.success && /^(over|budget) /.test(line), line + p.stderr);
    sizes.push(Number(p.stderr.toString().trim()));
  }
  console.log(name, "median peak KiB", median(sizes), line.split(" load_ns")[0]);
}

const rss = Bun.argv.indexOf("--rss");
if (rss >= 0) {
  const depth = await Bun.file(Bun.argv[rss + 1]!).text();
  for (const n of [1000, 50000, 100000]) {
    // Stop immediately after pushing the deepest frame.
    footprint("down " + n, lower(depth, "down", [BigInt(n)]).bytes, 1 + 7 * n);
    // One allocation of n Int64 cells. Return the length from the object.
    footprint("memory " + n, pack([[0,n], [16], [36], [24], [18,1], [48], [24], [18,2], [28], [32]]), 10);
  }
} else {
  if (!Bun.argv.includes("--no-build")) build();
  const source = await Bun.file(join(import.meta.dir, "../unknown-inputs/src/ProgramsImage.antt")).text();
  const n = 100000n;
  for (const f of ["s", "sref", "sfield"]) {
    measure(f, lower(source, f, [n]).bytes, String(n * (n + 1n) / 2n));
  }
}
