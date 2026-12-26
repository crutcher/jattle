// Run each projected image in its own process. Never use expected answers
// to select code, call arguments or the number of moves.
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { wanted } from "../evaluator/answer";
import { lower } from "./lower";

// Group calls by their head, even when an earlier instruction loaded
// the head. The result describes the first blocked instruction only.
export function classify(op: string, ops: string[]): string {
  if (op.startsWith("stop ")) return op;
  const foreign = /entry Foreign\.(\w+)/.exec(op);
  if (foreign) return foreign[1]!;
  const head = /\(call \[ global \d+ '(.*?)'(?=,| \])/.exec(op);
  if (head) return "call " + head[1];
  const via = /\(call \[ ssa (\d+)(?:,| \])/.exec(op);
  if (via) {
    const source = ops[+via[1]! - 1] ?? "";
    const read = /^eval \(arg \(global \d+ '(.*?)'\)\)$/.exec(source);
    if (read) return "call " + read[1];
    // A successful property read can itself produce the next callee.
    const property = /^eval \(call \[ global \d+ 'getproperty', ssa \d+, lit \(sym '(.*?)'\) \]\)$/.exec(source);
    if (property) return "call property " + property[1];
  }
  const global = /\(arg \(global \d+ '(.*?)'\)\)/.exec(op);
  if (global) return "read " + global[1];
  return op.replace(/\d+/g, "#").slice(0, 100);
}

export const binary = join(import.meta.dir, "../../../../bazel-bin/docs/frontier/rfc02/stackless/demo/demo");
export function build() {
  const result = Bun.spawnSync(["nice", "-n", "19", "bazel", "build", "--jobs=2", "//docs/frontier/rfc02/stackless/demo"],
    { cwd: import.meta.dir, stdout: "inherit", stderr: "inherit" });
  if (!result.success) throw Error("Build failed");
}

export function run(bytes: Uint8Array, budget: number) {
  const p = Bun.spawnSync(["nice", "-n", "19", binary, String(budget)], { stdin: bytes });
  const line = p.stdout.toString().trim();
  if (!p.success) throw Error("demo failed " + p.exitCode + " " + p.stderr);
  const m = /^(over|budget|not-covered|waiting) moves (\d+) frames (\d+) method (\d+) pc (\d+)(?: result (-?\d+|unit))? load_ns (\d+) ns (\d+)$/.exec(line);
  if (!m || +m[2]! > budget) throw Error("Unexpected reply " + line);
  return { reason: m[1]!, moves: +m[2]!, depth: +m[3]!, index: +m[4]!, pc: +m[5]!,
    result: m[6], load: +m[7]!, ns: +m[8]! };
}

// Run a second prefix to check the first handoff from wrapper to body.
function count() {
  let first = 0, passed = 0;
  let globalReads = 0, declarations = 0, onlyOne = 0;
  const dir = process.env.YARDSTICK ?? join(process.env.HOME!, "src/crutcher/verne-yardstick/corrected/images");
  const budget = Number(process.env.MOVES ?? "10000");
  if (!Number.isSafeInteger(budget) || budget < 1) throw Error("Expected a positive MOVES");
  const images = readdirSync(dir).filter(f => f.endsWith("Image.antt")).sort();
  if (!images.length) throw Error("No images");
  if (!Bun.argv.includes("--no-build")) build();
  const stops = new Map<string, number>(), omissions = new Map<string, number>();
  let inBody = 0, advanced = 0, started = 0, ended = 0, matched = 0, atLimit = 0, moves = 0, bytes = 0;
  const loads: number[] = [], sizes: number[] = [];
  for (const file of images) {
    const id = file.slice(0, -"Image.antt".length);
    const text = readFileSync(join(dir, file), "utf8");
    const image = lower(text, "t001", [], !Bun.argv.includes("--no-lift"));
    const r = run(image.bytes, budget);
    const method = image.methods[r.index], op = method?.ops[r.pc - 1] ?? "missing instruction";
    const omitted = method?.omitted.has(r.pc) ?? false;
    if (!Bun.argv.includes("--no-lift")) {
      const wrapper = image.methods.find(m => m.name === "t001");
      const pc = (wrapper?.ops.findIndex(op => op.includes("entry Foreign.jl_eval_thunk")) ?? -1) + 1;
      // The first two wrapper shapes reach this call after 44 or 45 moves.
      // Count only a measured entry at PC 2 after the world update, even if the
      // full run later returns to the wrapper or pushes more frames.
      if ((pc === 7 || pc === 8) && budget >= pc + 39) {
        const at = run(image.bytes, pc + 39);
        const body = image.methods[at.index];
        if (at.reason === "budget" && at.depth === 2 && at.pc === 2 && body?.name.startsWith("thunk#")) {
          first++;
          // The added latestworld has run. Attribute the next completed
          // move to the lowered instruction at this PC, even if it calls out.
          const following = r.moves - at.moves;
          if (following > 0) {
            passed++;
            const kind = classify(body.ops[at.pc - 1]!, body.ops);
            if (kind.startsWith("read ")) globalReads++;
            else if (kind === "call declare_global") declarations++;
            if (following === 1) onlyOne++;
          }
        }
      }
    }
    if (r.moves) started++;
    if (method?.name.startsWith("thunk#")) { inBody++; if (r.pc > 2) advanced++; }
    moves += r.moves;
    bytes += image.bytes.length;
    loads.push(r.load);
    sizes.push(image.bytes.length);
    if (r.reason === "over") {
      ended++;
      const src = readFileSync(join(dir, "Run" + id + ".antt"), "utf8");
      const want = wanted(src, text, "answer");
      // The supported fragment writes no bytes to either Julia stream.
      if (/^answer = report \w+ \(nth calls 0\)/m.test(src) &&
          /\ncalls = \[\n  \(struct \S+ empty, struct Nothing empty,/.test(text) &&
          r.result === "unit" && !want.out.length && !want.err.length) matched++;
    } else if (r.reason === "budget") atLimit++;
    else {
      const reason = classify(op, method?.ops ?? []);
      stops.set(reason, 1 + (stops.get(reason) ?? 0));
      if (omitted) omissions.set(reason, 1 + (omissions.get(reason) ?? 0));
    }
    if (Bun.argv.includes("--each")) console.log([id, r.reason, r.moves, r.depth, method?.name, r.pc, op, classify(op, method?.ops ?? []), omitted ? "omitted" : "encoded"].join("\t"));
  }
  const median = (xs: number[]) => xs.sort((a,b) => a-b)[Math.floor(xs.length / 2)];
  if (!Bun.argv.includes("--no-lift")) {
    console.log(`entered first imported body ${first} executed first lowered instruction ${passed}`);
    console.log(`first instruction counts | global read ${globalReads} global declaration ${declarations} other ${passed - globalReads - declarations}`);
    console.log(`no second move within budget ${onlyOne} of ${passed}`);
  }
  console.log(`images ${images.length} budget ${budget} entered ${started} in_body_at_stop ${inBody} past_first_pc ${advanced} over ${ended} rc1_matches ${matched} limit ${atLimit} moves ${moves}`);
  if (!ended) console.log("No ending comparisons ran.");
  console.log(`wire bytes ${bytes} median ${median(sizes)} median load_ns ${median(loads)}`);
  for (const [reason, n] of [...stops].sort((a,b) => b[1]-a[1]).slice(0, 10)) console.log(n, reason, "omitted", omissions.get(reason) ?? 0);
}

if (import.meta.main) count();
