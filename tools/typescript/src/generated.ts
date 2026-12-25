#!/usr/bin/env bun
/**
 * The generated files, and a check that each matches its generator (#141; ported from
 * `tools/python/generated.py`, #829).
 *
 *     bun tools/typescript/src/generated.ts           list each generator, its outputs, and what it needs
 *     bun tools/typescript/src/generated.ts --check   rerun each generator that can run here, and report any
 *                                                     output that differs from the checked-in file
 *
 * Every generator writes its files in place, so the check saves each output's bytes, reruns the
 * generator, compares, and always writes the saved bytes back: the working tree is left as it was,
 * clean or not. A generator that needs Julia runs only under the reference Julia
 * (tools/reference_julia); one that is not a pure function of the sources is listed, not run.
 */
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { cratePath } from "../lib/crate_dirs.ts";
import { OUTPUTS as builtinsOutputs } from "./builtins_table.ts";
import { haveReferenceJulia, juliaCommand, referenceJulia, ROOT } from "../lib/toolkit.ts";

/**
 * A generator, how to run it, and its outputs; `needs` is null, "julia" (the reference Julia), or a
 * reason it can't be rerun as a check.
 */
export type Generator = { gen: string; command: string[] | null; outputs: string[]; needs: string | null };

export function generators(): Generator[] {
  const lexer = cratePath("lexer");
  const syntax = cratePath("syntax");
  const julia = (script: string) => juliaCommand(script);
  return [
    {
      gen: "tools/typescript/src/kinds.ts",
      command: ["bun", "tools/typescript/src/kinds.ts"],
      outputs: [`${lexer}/src/kinds.rt`, `${lexer}/specs/Kinds.antt`, `${lexer}/lemmas/Kinds.antt`, `${lexer}/proofs/Kinds.antt`],
      needs: null,
    },
    {
      gen: `${syntax}/matchers/names.py`,
      command: ["python3", `${syntax}/matchers/names.py`],
      outputs: [`${lexer}/src/names.rt`, `${syntax}/matchers/src/names.rt`],
      needs: null,
    },
    {
      gen: "tools/typescript/src/classes.ts",
      command: ["bun", "tools/typescript/src/classes.ts"],
      outputs: [`${syntax}/specs/Classes.antt`, `${syntax}/src/classes.rt`, `${syntax}/lemmas/Classes.antt`],
      needs: "julia",
    },
    {
      gen: "tools/julia/unicode_tables.jl",
      command: julia("tools/julia/unicode_tables.jl"),
      outputs: [
        `${lexer}/specs/Unicode.antt`,
        `${lexer}/src/unicode.rt`,
        `${lexer}/proofs/UnicodeTables.antt`,
        `${cratePath("unicode")}/proofs/Tables.antt`,
        `${cratePath("unicode")}/src/grapheme_table.rt`,
        `${cratePath("unicode")}/specs/GraphemeTable.antt`,
        `${cratePath("unicode")}/src/grapheme_samples.rt`,
        `${cratePath("unicode")}/src/bidi_samples.rt`,
        `${cratePath("unicode")}/src/category.rt`,
        `${cratePath("unicode")}/specs/Category.antt`,
        `${cratePath("unicode")}/src/width.rt`,
        `${cratePath("unicode")}/specs/Width.antt`,
      ],
      needs: "julia",
    },
    {
      gen: "tools/julia/base_names.jl",
      command: julia("tools/julia/base_names.jl"),
      outputs: [`${cratePath("eval")}/src/base_names.rt`, `${cratePath("eval")}/specs/BaseNames.antt`],
      needs: "julia",
    },
    {
      gen: "tools/julia/base_methods.jl",
      command: julia("tools/julia/base_methods.jl"),
      outputs: [`${cratePath("eval")}/src/base_methods.rt`, `${cratePath("eval")}/specs/BaseMethods.antt`],
      needs: "julia",
    },
    {
      gen: "tools/julia/builtin_types.jl",
      command: julia("tools/julia/builtin_types.jl"),
      outputs: [`${cratePath("types")}/src/builtins.rt`],
      needs: "julia",
    },
    {
      gen: "tools/julia/build_ids.jl",
      command: julia("tools/julia/build_ids.jl"),
      outputs: [`${cratePath("types")}/src/build_ids.rt`],
      needs: "julia",
    },
    {
      gen: "tools/julia/nfc_tables.jl",
      command: julia("tools/julia/nfc_tables.jl"),
      outputs: [`${cratePath("normalize")}/src/tables.rt`, `${cratePath("normalize")}/src/samples.rt`],
      needs: "julia",
    },
    {
      gen: "tools/typescript/src/builtins_table.ts",
      command: [process.execPath, "tools/typescript/src/builtins_table.ts"],
      outputs: builtinsOutputs,
      needs: null,
    },
    {
      gen: "tools/typescript/src/answer_unfolded.ts",
      command: null,
      outputs: [`${lexer}/proofs/LexerUnfolded.antt`, `${lexer}/proofs/LiteralsUnfolded.antt`, `${lexer}/proofs/OpsUnfolded.antt`],
      needs: "answers the goals `lexer.dev` reports open, so a rerun needs the three files emptied and a Bazel run",
    },
  ];
}

const read = (path: string) => (existsSync(path) ? readFileSync(path) : null);

/**
 * Reruns one generator in `root`: the outputs that differ from what was there, or the last line of its
 * error if it failed. The files are restored either way.
 */
export function checkOne(command: string[], outputs: string[], root: string = ROOT): { differ: string[] | null; err: string[] | null } {
  const saved = new Map(outputs.map((o) => [o, read(join(root, o))]));
  try {
    const [cmd = "", ...args] = command;
    const run = spawnSync(cmd, args, { cwd: root, encoding: "utf8" });
    if (run.error) throw run.error;
    if (run.status !== 0) {
      const stderr = (run.stderr ?? "").trim();
      return { differ: null, err: stderr ? stderr.split(/\r\n|[\n\r]/).slice(-1) : ["failed"] };
    }
    const differ = outputs.filter((o) => {
      const now = read(join(root, o));
      const was = saved.get(o) ?? null;
      return now === null || was === null ? now !== was : !now.equals(was);
    });
    return { differ, err: null };
  } finally {
    for (const [o, data] of saved) {
      if (data === null) rmSync(join(root, o), { force: true });
      else writeFileSync(join(root, o), data);
    }
  }
}

export function main(argv: string[]): number {
  let check = false;
  for (const a of argv) {
    if (a === "--check") check = true;
    else if (a === "-h" || a === "--help") {
      console.log("usage: generated.ts [--check]");
      return 0;
    } else {
      console.error(`usage: generated.ts [--check]\ngenerated.ts: error: unrecognized arguments: ${a}`);
      return 2;
    }
  }
  if (!check) {
    for (const { gen, outputs, needs } of generators()) console.log(`${gen}: ${outputs.join(", ")}` + (needs ? ` (needs ${needs})` : ""));
    return 0;
  }
  const haveJulia = haveReferenceJulia();
  let bad = 0;
  for (const { gen, command, outputs, needs } of generators()) {
    if ((needs !== null && needs !== "julia") || command === null) {
      console.log(`${gen}: not rerun (${needs})`);
      continue;
    }
    if (needs === "julia" && !haveJulia) {
      console.log(`${gen}: skipped, since julia ${referenceJulia()} isn't on the path`);
      continue;
    }
    const { differ, err } = checkOne(command, outputs);
    if (err) {
      console.log(`${gen}: the generator failed: ${err.join(" ")}`);
      bad += 1;
    } else if (differ?.length) {
      console.log(`${gen}: differs from its generator: ${differ.join(", ")}`);
      bad += 1;
    } else console.log(`${gen}: current`);
  }
  return bad ? 1 : 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
