// Build //docs/frontier/rfc02/base-compiled/bench:calls, then run bun bench/measure.ts.
// Raw samples go to stdout. Medians in ns per call go to stderr.
import { resolve } from "node:path";

const calls = resolve(import.meta.dir, "../../../../../bazel-bin/docs/frontier/rfc02/base-compiled/bench/calls");
const julia = process.env.JULIA || process.env.HOME + "/.local/opt/julia-1.14.0-rc1/bin/julia";
const answers = new Map<string, string>();
const samples = new Map<string, number[]>();

function run(cmd: string[]) {
    const r = Bun.spawnSync(cmd, { stderr: "inherit" });
    if (!r.success) throw new Error("failed to run " + cmd[0]);
    for (const row of r.stdout.toString().trim().split("\n")) {
        const [engine, name, trial, count, elapsed, word, extra] = row.split(" ");
        const key = name + "\t" + engine;
        const times = samples.get(key) ?? [];
        if (!name || !engine || extra !== undefined || Number(trial) !== times.length ||
            Number(count) !== 1_000_000 || !Number.isSafeInteger(Number(elapsed)) ||
            Number(elapsed) <= 0 || !word || !/^\d+$/.test(word)) throw new Error(row);
        if (answers.has(name) && answers.get(name) !== word) throw new Error("disagreement at " + row);
        answers.set(name, word);
        times.push(Number(elapsed) / Number(count));
        samples.set(key, times);
        console.log(row.replaceAll(" ", "\t"));
    }
}

console.log("engine\tfunction\ttrial\tcalls\ttotal_ns\tword");
run([calls]);
run([julia, "-O1", "--startup-file=no", "--threads=1", resolve(import.meta.dir, "calls.jl")]);

for (const name of answers.keys()) {
    for (const engine of ["generated", "julia"]) {
        if (!samples.has(name + "\t" + engine)) throw new Error("missing " + engine + " " + name);
    }
}
console.error("function\tengine\tmedian_ns");
for (const [key, times] of samples) {
    if (times.length !== 6) throw new Error("expected warmup and five samples for " + key);
    console.error(key + "\t" + times.slice(1).sort((a, b) => a - b)[2]);
}
