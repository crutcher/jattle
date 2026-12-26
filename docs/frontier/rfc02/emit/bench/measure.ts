// Check every row, including trial zero. Emit the raw samples on stdout.
// With one TSV argument, check and summarize a previous run instead.
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const engines = ["julia", "emit", "interpreted"];
const calls = [512, 128, 1];

// Path costs follow unknown-inputs/src/{S,Gcds,Power,Pairs,Twice}.antt.
// gcds takes the left path twice. pairs visits its inner body 91*90/2 times.
// The exponent has 63 bits, 32 set. Each set bit adds a multiplication.
// The two calls from twice each include dispatch in the move count of s.
const sumMoves = (n: number) => 3 + 24 * n + 12;
const cases = [
    { name: "s", moves: sumMoves(4096), bits: "8390656" },
    { name: "gcds", moves: 3 + 36 * 2 + 35 * 4095 + 18, bits: "1" },
    { name: "power", moves: 4 + 63 * 260 + 32 * 7 + 12, bits: "10947891158217016755" },
    { name: "pairs", moves: 3 + 23 * 91 + 22 * 4095 + 9, bits: "121485" },
    { name: "twice", moves: 3 + sumMoves(2048) + 1 + sumMoves(2048) + 5, bits: "4196352" },
    { name: "total", moves: 3 + 70 * 1024 + 16, bits: "1024" },
    // At each step the odd part loses one of its 62 set bits.
    { name: "Base.gcd", moves: 326 + 328 * 62 + 251 + 1, bits: "1" },
];

const header = "trial\tengine\tfunction\tcalls\ttotal_ns\tmoves\tword";

function measure() {
    const bench = resolve(import.meta.dir, "../../../../../bazel-bin/docs/frontier/rfc02/emit/bench/bench");
    const julia = process.env.JULIA || process.env.HOME + "/.local/opt/julia-1.14.0-rc1/bin/julia";
    const result = Bun.spawnSync([
        julia, "-O1", "--startup-file=no", "--threads=1", resolve(import.meta.dir, "calls.jl"), bench,
    ], { stderr: "inherit" });
    if (!result.success) throw new Error("benchmark failed");
    return header + "\n" + result.stdout.toString();
}

if (process.argv.length > 3) throw new Error("usage: bun bench/measure.ts [samples.tsv]");
const file = process.argv[2];
const lines = (file ? readFileSync(file, "utf8") : measure()).trimEnd().split("\n");
if (lines[0] !== header || lines.length !== 1 + 42 * engines.length * cases.length) {
    throw new Error("expected a TSV header, warmup and 41 complete rounds");
}

const samples = cases.map(() => engines.map(() => [] as number[]));
let cursor = 1;
for (let trial = 0; trial <= 41; trial++) {
    for (let slot = 0; slot < engines.length; slot++) {
        const arm = (trial + slot) % engines.length;
        for (const [i, test] of cases.entries()) {
            const line = lines[cursor++]!;
            const [round, engine, name, count, ns, moves, bits, extra] = line.split("\t");
            if (extra !== undefined || round !== String(trial) || engine !== engines[arm] ||
                name !== test.name || count !== String(calls[arm]) || !ns || !/^[1-9]\d*$/.test(ns) ||
                !Number.isSafeInteger(Number(ns)) || bits !== test.bits ||
                moves !== (engine === "julia" ? "-" : String(test.moves))) {
                throw new Error("unexpected sample on line " + cursor + " — " + line);
            }
            if (trial) samples[i]![arm]!.push(Number(ns) / Number(count));
        }
    }
}
if (!file) console.log(lines.join("\n"));

// Keep trial order until each pair has been divided.
function quartiles(values: number[]) {
    const sorted = [...values].sort((a, b) => a - b);
    return [sorted[10]!, sorted[20]!, sorted[30]!];
}

console.error("function\tjulia_ns\temit_ns\tinterpreted_ns\tinterpreted/emit_Q1_median_Q3\tjulia/emit_Q1_median_Q3");
for (const [i, test] of cases.entries()) {
    const times = samples[i]!;
    const medians = times.map(t => quartiles(t)[1]!.toFixed(3));
    const ratios = [2, 0].map(arm => {
        const paired = times[arm]!.map((t, trial) => t / times[1]![trial]!);
        return quartiles(paired).map(v => v.toPrecision(5)).join("/");
    });
    console.error([test.name, ...medians, ...ratios].join("\t"));
}
