// Run after bazel build. Emit raw observations on stdout, medians on stderr.
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const kernel = resolve(import.meta.dir, "../../../../../bazel-bin/docs/frontier/rfc02/plain-rattle/bench/calls");
const julia = process.env.JULIA || process.env.HOME + "/.local/opt/julia-1.14.0-rc1/bin/julia";
const jl = [julia, "-O1", "--startup-file=no", "--threads=1"];
const source = resolve(import.meta.dir, "calls.jl");
const load = () => readFileSync("/proc/loadavg", "utf8").split(" ")[0]!;
const functions = ["gcds", "s", "power", "pairs"];
const results = new Map<string, string>();

function run(engine: string, cmd: string[]) {
    const before = load();
    const r = Bun.spawnSync(cmd, { stderr: "inherit" });
    const after = load();
    if (!r.success) throw new Error(engine + " failed");
    const rows = r.stdout.toString().trim().split("\n");
    if (rows.length !== 24) throw new Error("expected a warm pass and five samples");
    const timings = functions.map(() => [] as number[]);
    rows.forEach((row, index) => {
        const [name, trial, calls, ns, word] = row.split(" ");
        const slot = index % functions.length;
        if (!name || name !== functions[slot] || Number(trial) !== Math.floor(index / 4) ||
            !(Number(calls) > 0 && Number(ns) > 0) || !word || !/^\d+$/.test(word)) throw new Error(row);
        if (results.has(name) && results.get(name) !== word) throw new Error(engine + " disagrees at " + row);
        results.set(name, word);
        if (trial !== "0") timings[slot]!.push(Number(ns) / Number(calls));
        console.log([engine, name, trial, calls, ns, word, before, after].join("\t"));
    });
    console.error(engine, "load", before, after, "ns/call", timings.map(t => t.sort((a, b) => a - b)[2]));
}
console.log("engine\tfunction\ttrial\tcalls\ttotal_ns\tword\tload1_before\tload1_after");
run("Rattle", [kernel]);
run("Julia", [...jl, source, "100000"]);
run("min", [...jl, "--compile=min", source, "100"]);
