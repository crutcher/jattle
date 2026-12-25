#!/usr/bin/env bun
/**
 * Times `verne` binaries on the programs in `tests/bench` (#121), so that a claim of "faster" has a
 * before and an after from the same machine and the same minute.
 *
 * To compare a change with what it starts from, keep a copy of the binary built before it:
 *
 *     bazel build //crates/verne/cli/verne && cp bazel-bin/crates/verne/cli/verne/verne /var/tmp/before
 *     # make the change, build again
 *     bun tools/typescript/src/bench.ts /var/tmp/before bazel-bin/crates/verne/cli/verne/verne
 *
 * The binaries take turns, program by program, so that a busy spell falls on all of them. Each cell is
 * the median CPU time (user and system) of `--runs` runs, and how many times faster than the first
 * binary it is. The spread beside it is the slowest run over the fastest, of the worst cell in the row.
 * It fails if two binaries print different things.
 *
 *     --julia      adds `julia --compile=min`, the reference Julia's own interpreter, its start included (0.02 s)
 *     --runs N     runs of each (5)
 *     --only TEXT  only the programs whose name holds TEXT
 */
import { mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { loadavg, tmpdir } from "node:os";
import { basename, join, resolve } from "node:path";
import { JULIA, ROOT, juliaVersion, referenceJulia } from "../lib/toolkit.ts";

/** The middle of the times; of an even number, the mean of the middle two. */
export function median(times: number[]): number {
  const s = [...times].sort((a, b) => a - b);
  const mid = s.length >> 1;
  return s.length % 2 === 1 ? (s[mid] ?? NaN) : ((s[mid - 1] ?? NaN) + (s[mid] ?? NaN)) / 2;
}

/** `k` functions of one method, then `calls` calls of another: what a call costs in a big program. */
export function manyFunctions(k: number, calls: number): string {
  const others = Array.from({ length: k }, (_, i) => `k${i}(x) = x\n`).join("");
  return `${others}h(x) = 1\nfunction f(n)\n    s = 0\n    i = 0\n    while i < n\n        i += 1\n        s += h(i)\n    end\n    s\nend\nprintln(f(${calls}))\n`;
}

/** A row's cells: each time, and from the second on, how many times faster than the first it is. */
export function cells(medians: number[]): string[] {
  const first = medians[0] ?? NaN;
  return medians.map((m, i) => (i === 0 ? `${m.toFixed(2)} s` : `${m.toFixed(2)} s (${(first / m).toFixed(1)}×)`));
}

/** The rows as a Markdown table. */
export function table(header: string[], rows: string[][]): string {
  const line = (r: string[]) => `| ${r.join(" | ")} |`;
  return [line(header), line(header.map(() => "---")), ...rows.map(line)].join("\n");
}

/** A column's title for each binary: its file's name, or its path where two share a name. */
export function titles(paths: string[]): string[] {
  const names = paths.map((p) => basename(p));
  return names.map((n, i) => (names.indexOf(n) === names.lastIndexOf(n) ? n : (paths[i] ?? n)));
}

export type Options = { binaries: string[]; runs: number; only: string; julia: boolean };

/** The arguments read, or what is wrong with them. */
export function options(args: string[]): Options | string {
  const o: Options = { binaries: [], runs: 5, only: "", julia: false };
  for (let i = 0; i < args.length; i++) {
    const a = args[i] ?? "";
    if (a === "--julia") o.julia = true;
    else if (a === "--runs") {
      o.runs = Number(args[++i]);
      if (!Number.isInteger(o.runs) || o.runs < 1) return "--runs wants a whole number from 1";
    } else if (a === "--only") {
      const text = args[++i];
      if (text === undefined) return "--only wants a name";
      o.only = text;
    } else if (a.startsWith("--")) return `no option ${a}`;
    else o.binaries.push(a);
  }
  return o.binaries.length === 0 ? "name at least one verne binary" : o;
}

/** One run, in the repository's root, where `juliaVersion` asked: its CPU seconds and what it printed. */
function run(command: string[], file: string): { time: number; out: string } {
  const r = Bun.spawnSync([...command, file], { cwd: ROOT, stdout: "pipe", stderr: "pipe" });
  if (r.exitCode !== 0) throw new Error(`${command.join(" ")} ${file} ended with ${r.exitCode}: ${r.stderr.toString().slice(0, 300)}`);
  return { time: Number(r.resourceUsage.cpuTime.total) / 1e6, out: r.stdout.toString() };
}

export function main(args: string[]): number {
  const o = options(args);
  if (typeof o === "string") {
    console.error(`error: ${o}\nusage: bun tools/typescript/src/bench.ts [--julia] [--runs N] [--only TEXT] BINARY...`);
    return 2;
  }
  const here = join(ROOT, "tests", "bench");
  const made = mkdtempSync(join(tmpdir(), "verne-bench-"));
  try {
    writeFileSync(join(made, "many_functions.jl"), manyFunctions(500, 2000));
    const files = [...readdirSync(here).filter((f) => f.endsWith(".jl")).sort().map((f) => join(here, f)), join(made, "many_functions.jl")]
      .filter((f) => basename(f).includes(o.only));
    const commands = o.binaries.map((b) => [resolve(b)]);
    if (o.julia) {
      const wanted = referenceJulia();
      const found = juliaVersion();
      if (found !== wanted) {
        console.error(`error: --julia wants julia ${wanted} on the PATH, or in $JULIA, and found ${found ?? "none"}`);
        return 2;
      }
      commands.push([JULIA, "--startup-file=no", "--compile=min"]);
    }
    const load = () => loadavg().map((x) => x.toFixed(1)).join(" ");
    const before = load();
    const rows: string[][] = [];
    for (const file of files) {
      const times: number[][] = commands.map(() => []);
      let printed: string | null = null;
      for (let r = 0; r < o.runs; r++) {
        for (const [i, command] of commands.entries()) {
          const { time, out } = run(command, file);
          times[i]?.push(time);
          printed ??= out;
          if (out !== printed) {
            console.error(`error: ${basename(file)}: ${command[0]} printed ${JSON.stringify(out.slice(0, 80))}, and the first ${JSON.stringify(printed.slice(0, 80))}`);
            return 1;
          }
        }
      }
      const spread = Math.max(...times.map((t) => Math.max(...t) / Math.min(...t)));
      rows.push([basename(file, ".jl"), ...cells(times.map(median)), `${((spread - 1) * 100).toFixed(0)}%`]);
    }
    const names = [...titles(o.binaries), ...(o.julia ? ["julia --compile=min"] : [])];
    console.log(table(["program", ...names, "spread"], rows));
    console.log(`\nmedian CPU time of ${o.runs}, taking turns; load average ${before} before, ${load()} after`);
    return 0;
  } finally {
    rmSync(made, { recursive: true });
  }
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
