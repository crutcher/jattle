// Run trusted Julia input. Export traces a call more than once.
// Keep definitions at top level and give script variables local slots
// by putting the executable suffix in one function, without shifting lines.
import { basename } from "node:path";
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { parseArgs } from "node:util";
import { julia } from "../evaluator/find";
import { command, here, read, Run, scratch } from "./file";
import type { Graph } from "./graph";

function firstStatement(lines: string[]) {
  let inDefinition = false;
  for (const [i,line] of lines.entries()) {
    if (inDefinition) {
      if (/^end\b/.test(line)) inDefinition = false;
      continue;
    }
    if (/^\s*(#|$)/.test(line) || /^(?:using|import|const)\s/.test(line)) continue;
    if (/^(?:function|(?:mutable )?struct|module|macro|abstract type)\s/.test(line)) {
      inDefinition = !/\bend\s*(#.*)?$/.test(line);
      continue;
    }
    if (/^[\p{L}_][\p{L}\d_!]*\(.*\)\s*=(?!=)/u.test(line)) continue;
    return i + 1;
  }
  throw Error("Expected a script body after the definitions. Specify its first line with --line N.");
}

function positive(value: string | undefined, fallback: number, max: number) {
  if (value === undefined) return fallback;
  const n = Number(value);
  if (Number.isSafeInteger(n) && n > 0 && n <= max) return n;
  throw Error("Expected an integer from 1 to " + max);
}

export function outputs(g: Graph) {
  const cursor = g.roots.at(-1)!;
  for (const pair of g.list(g.get(cursor, "log")).reverse()) {
    const request = g.get(pair, 0);
    if (g.tag(request) !== "write") continue;
    const fd = g.num(g.get(request, 0)), bs = g.bytes(g.get(request, 1));
    if (fd === 1) process.stdout.write(bs);
    if (fd === 2) process.stderr.write(bs);
  }
}

export function record(args: string[]) {
  const { values, positionals } = parseArgs({ args, allowPositionals: true, options: {
    always: { type: "boolean" }, line: { type: "string" }, out: { type: "string" },
    stdin: { type: "string" }, stride: { type: "string" }, limit: { type: "string" },
  } });
  if (positionals.length !== 1)
    throw Error("record.ts FILE.jl [--always] [--out FILE] [--line N] [--stdin FILE] [--stride N] [--limit N]");
  const path = positionals[0]!, out = values.out ?? path + ".crash";
  const source = read(path), lines = source.split("\n");
  const line = values.line ? positive(values.line, 1, lines.length) : firstStatement(lines);
  const stride = positive(values.stride, 4096, 65536), limit = positive(values.limit, 20000000, 1000000000);
  const input = values.stdin ? readFileSync(values.stdin) : Buffer.alloc(0);
  lines[line-1] = "function t000(); " + lines[line-1];
  const dir = scratch();
  try {
    writeFileSync(dir + "/input.jl", lines.join("\n") + "\nend\n");
    // The exporter probes and settles globals with repeated calls.
    // Give it identical passes for programs that consume the full input.
    // The recorded definition run receives just one copy.
    const trace = command(dir, [julia(), "-O1", "--startup-file=no", "--threads=1", "-C", "x86-64",
      here + "/../definition/tools/export.jl", "--batch", "input.jl", "src"],
      Buffer.concat(Array(16).fill(input))).toString();
    if (!/ (?:0 calls, 1 throws|1 calls, 0 throws), 0 programs left out/.test(trace))
      throw Error("Expected one exportable call. Names like t001 and x001 are reserved.\n" + trace.slice(0, 600));
    const run = new Run(dir, { name: basename(path), source, line, image: read(dir + "/src/InputImage.antt"),
      stdin: input.toString("base64"), stride });
    const { graph: g, seconds } = run.compute(limit, stride);
    outputs(g);
    const root = g.roots.at(-1)!, over = g.get(g.get(root, "state"), "over");
    const end = g.tag(over) === "none" ? undefined : g.get(over, 0);
    const kind = end ? g.tag(end) : "limit";
    const reason = kind === "stops" ? g.text(g.get(g.get(end!, 0), 0)) : "";
    const ending = kind + (reason ? " (" + reason + ")" : "");
    const report = `${ending}, ${g.moves} moves in ${seconds.toFixed(3)} s, ${g.num(g.get(root,"seen"))} replies`;
    if (kind === "uncaught" || values.always) {
      const size = run.save(out, g, ending);
      console.error(`${report}, ${g.roots.length} checkpoints, ${size} bytes in ${out}`);
    } else console.error(report);
    if (kind === "limit" || kind === "stops") process.exitCode = 2;
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

if (import.meta.main) {
  try { record(Bun.argv.slice(2)); }
  catch (e) { console.error((e as Error).message); process.exitCode = 1; }
}
