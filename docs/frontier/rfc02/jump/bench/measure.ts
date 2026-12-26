// From jump, after building the two binaries as in the README.
// Raw rows go to stdout. Report medians on stderr after checking results.
import { resolve } from "node:path";

const bin = resolve(import.meta.dir, "../../../../../bazel-bin/docs/frontier/rfc02");
const bench = bin + "/jump/bench/bench";
const plain = bin + "/plain-rattle/bench/calls";
const sum = 50000005000000;
const moves = 3 + 24 * 10000000 + 12;
const samples = new Map<string, number[]>();
const ratios: number[] = [];

function record(name: string, value: number) {
    const all = samples.get(name) ?? [];
    all.push(value);
    samples.set(name, all);
}

function rows(command: string[], functions: string[], trials: number, batch: number) {
    const result = Bun.spawnSync(command, { stderr: "inherit" });
    if (!result.success) throw new Error("Benchmark failed");
    const lines = result.stdout.toString().trim().split("\n");
    if (lines.length !== trials * functions.length) throw new Error("Missing rows");
    let control = 0;
    for (const [index, row] of lines.entries()) {
        const [label, ...fields] = row.split(" ");
        const [trial, count, ns, answer] = fields.map(Number);
        const fail = () => { throw new Error("Unexpected timing row " + row); };
        if (label !== functions[index % functions.length] ||
            trial !== Math.floor(index / functions.length) || fields.length !== 4 || !(ns > 0)) fail();
        const baseline = command[0] === plain;
        if (baseline && label !== "s" && label !== "gcds") continue;
        const gcd = label === "gcds" || label === "unmetered";
        const expected = baseline ? 1 : label === "unmetered" ? 0 : label === "round" ? 24000000 :
            gcd ? 3 + 36 * 1000002 + 18 : moves;
        if (count !== expected || answer !== (gcd ? 1 : sum)) fail();
        const name = baseline ? "plain_" + label : label;
        console.log([name, batch, trial, count, ns, answer].join("\t"));
        if (trials > 1 && trial === 0) continue;
        record(name, ns);
        if (name === "unmetered") control = ns;
        if (name === "gcds") {
            if (control <= 0) fail();
            ratios.push(ns / control);
            control = 0;
        }
    }
}

console.log("case\tbatch\ttrial\tcount\tns\tanswer");
for (let batch = 0; batch < 5; batch++) {
    rows([plain], ["gcds", "s", "power", "pairs"], 6, batch);
    rows([bench], ["unmetered", "gcds", "jump", "osr", "round"], 6, batch);
}
for (let batch = 0; batch < 3; batch++) rows([bench, "full"], ["interpreted"], 1, batch);

for (const [name, times] of samples) {
    times.sort((a, b) => a - b);
    const median = times[Math.floor(times.length / 2)]!;
    console.error(name, "samples", times.length, "median ns", median, "range", times[0], times.at(-1));
    if (name === "round") console.error("ns per one-round jump", median / 1000000);
}
ratios.sort((a, b) => a - b);
console.error("gcds paired time ratio Q1, median, Q3", ratios[6], ratios[12], ratios[18]);
console.error("ratios above two", ratios.filter(r => r > 2).length, "of", ratios.length);
