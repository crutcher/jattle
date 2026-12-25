#!/usr/bin/env bun
/**
 * Summarizes the open goals of a Rattle crate's proofs, with the facts each goal may use (ported from
 * `tools/python/goals.py`, #829).
 *
 *     bun tools/typescript/src/goals.ts //crates/math/nat:nat                 run the crate's .dev target, and summarize
 *     bun tools/typescript/src/goals.ts //crates/math/nat:nat --only add_     only the functions whose names start so
 *     bun tools/typescript/src/goals.ts --from FILE                      summarize output saved earlier
 *     bun tools/typescript/src/goals.ts ... --skeleton                   also print an answer to fill in for each goal
 *     bun tools/typescript/src/goals.ts ... --full GOAL                  print one goal's whole context, as Rattle gave it
 *
 * For each goal, it lists the facts by name with their fields, as an answer cites them
 * (`known.limb.ensures.value`). Errors that aren't open goals (syntax, types, a failed `grind`) are
 * printed as they are. It exits 1 if a goal is open.
 */
import { readFileSync } from "node:fs";
import { ANSI, parse, run } from "../lib/devout.ts";

const USAGE = "usage: goals.ts [--only ONLY] [--from SOURCE] [--skeleton] [--full FULL] [target]";

/** The summary of `text`, a `.dev` output, as lines; and how many goals are open. */
export function summarize(text: string, crate: string, opts: { skeleton?: boolean; full?: string | null } = {}): [string[], number] {
  const out: string[] = [];
  const needs: string[] = [];
  for (const item of parse(text)) {
    if (item.kind === "error") {
      out.push(item.text, "");
      continue;
    }
    out.push(`${item.fn}  (${item.loc})`);
    for (const { goal, line, claim, facts, block } of item.goals) {
      const name = `${item.fn}-${goal}`;
      needs.push(name);
      if (opts.full === goal || opts.full === name) {
        out.push(block.join("\n"));
        continue;
      }
      out.push(`  ${goal}, line ${line}`);
      // Python's `claim[:300]`, by code points.
      out.push(`    claim: ${[...claim].slice(0, 300).join("")}`);
      for (const [fact, paths] of facts) {
        out.push(`    ${fact}: ${paths.map((p) => (p.includes(".") ? p.slice(p.indexOf(".") + 1) : p)).join(", ")}`);
      }
    }
    out.push("");
  }
  if (opts.skeleton && needs.length) {
    out.push(`from Rattle.${crate}.crate.needs use\n    ` + needs.map((n) => n + "-goal").join(", "));
    for (const n of needs) out.push(`\npub ${n} {𝓁} : ${n}-goal {𝓁}\n${n} known = ?`);
  }
  out.push(needs.length ? `${needs.length} open goal(s)` : "no open goals");
  return [out, needs.length];
}

export function main(argv: string[]): number {
  let target: string | undefined;
  let only: string | undefined;
  let source: string | undefined;
  let full: string | undefined;
  let skeleton = false;
  for (let i = 0; i < argv.length; i++) {
    let a = argv[i] ?? "";
    let value: string | undefined;
    const eq = a.indexOf("=");
    if (a.startsWith("--") && eq > 0) [a, value] = [a.slice(0, eq), a.slice(eq + 1)];
    const next = () => {
      const v = value ?? argv[++i];
      if (v === undefined) throw new Usage(`argument ${a}: expected one argument`);
      return v;
    };
    try {
      if (a === "-h" || a === "--help") {
        console.log(USAGE);
        return 0;
      } else if (a === "--only") only = next();
      else if (a === "--from") source = next();
      else if (a === "--full") full = next();
      else if (a === "--skeleton") skeleton = true;
      else if (a.startsWith("-") || target !== undefined) throw new Usage(`unrecognized arguments: ${a}`);
      else target = a;
    } catch (e) {
      if (e instanceof Usage) return usage(e.message);
      throw e;
    }
  }
  let text: string;
  if (source) text = readFileSync(source, "utf8").replace(ANSI, "");
  else if (target) text = run(target, only);
  else return usage("give a target or --from FILE");
  const crate = target ? (target.split(":").at(-1) ?? target) : "CRATE";
  const [out, count] = summarize(text, crate, { skeleton, full });
  console.log(out.join("\n"));
  return count ? 1 : 0;
}

class Usage extends Error {}

function usage(message: string): number {
  console.error(`${USAGE}\ngoals.ts: error: ${message}`);
  return 2;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
