#!/usr/bin/env bun
/**
 * The forms that lowering's refinement theorem leaves out, and whether an open issue tracks each
 * (RFC 04, Proposal 3; under #829).
 *
 * `lower-refines` is proved in every build, so a new form either joins it or is left out by a clause.
 * There are two kinds of clause, and nothing else in the build shows either:
 * - `Supp (suc n) c (sc.r_new …) = ⊥` (`lower/proofs/Refine.antt`): the theorem's premise refuses the
 *   form, or part of it if `⊥` is only one branch of the clause;
 * - `has_def (struct_decl …) = true` (`lower/specs/Desugar.antt`): from a statement with the form on,
 *   `run_program` runs a program by `eval_ir_in`, which the theorem isn't about. Once a theorem relates
 *   the two modes (`eval.modes-agree`), this leaves nothing out, and its entry in `SOURCES` goes.
 *
 * It doesn't follow `Supp` into its helpers: `Links P (op ∷ []) = ⊥`, a chain that ends in a lone
 * operator, isn't listed.
 *
 * An issue is cited beside a clause by `#N` in a comment on its line, or, if there is none there, in the
 * comment directly above it or above the run of such clauses it is in. The issue must be open: a
 * citation outlives its issue (the five `Supp` clauses cited #656 after it closed), so GitHub is asked
 * for each one's state.
 *
 *     bun tools/typescript/src/escapes.ts            a warning for each clause with no open issue
 *     bun tools/typescript/src/escapes.ts --all      every clause, with what it cites
 *     bun tools/typescript/src/escapes.ts --offline  don't ask GitHub: only a missing citation warns
 *     bun tools/typescript/src/escapes.ts --root DIR another checkout
 *
 * It exits with 0 whether or not it warns, and with 1 if it finds no clause of `Supp` or `has_def` to
 * read, since it would then say nothing for the wrong reason.
 */
import { readFileSync } from "node:fs";
import { join } from "node:path";

const REPO = "crutcher/verne";

/** A predicate whose clauses can leave a form out: where it is, the right side that does, and why. */
export interface Source {
  file: string;
  predicate: string;
  escape: string;
  why: string;
}

export const SOURCES: Source[] = [
  { file: "crates/verne/lower/proofs/Refine.antt", predicate: "Supp", escape: "⊥", why: "`Supp` is `⊥`" },
  { file: "crates/verne/lower/specs/Desugar.antt", predicate: "has_def", escape: "true", why: "`has_def` is true" },
];

export interface Escape {
  file: string;
  /** From 1. */
  line: number;
  form: string;
  /** Whether only some of the clause's right side is the escape. */
  partly: boolean;
  why: string;
  issues: number[];
}

export type State = "open" | "closed" | "unknown";

export class SourceError extends Error {}

// This repository's issues only: not `owner/repo#9`.
const cited = (comment: string) => [...comment.matchAll(/(?<![\w.])#(\d+)\b/g)].map((m) => Number(m[1]));

/** A line's code, and its comment (`""` for none). */
function parts(l: string): [string, string] {
  const at = l.search(/(?:^|\s)--/);
  return at < 0 ? [l, ""] : [l.slice(0, at), l.slice(at)];
}

/** The constructor that a clause's last argument matches: `r_new` of `Supp (suc n) c (sc.r_new t ns)`. */
export function formOf(left: string): string {
  const s = left.trimEnd();
  let start = s.length;
  let depth = 0;
  while (start > 0) {
    const c = s[start - 1];
    if (c === ")") depth += 1;
    else if (c === "(") depth -= 1;
    else if (c === " " && depth === 0) break;
    start -= 1;
  }
  const head = s.slice(start).replace(/^\(+/, "").split(/[\s)]/)[0] ?? "";
  return head.split(".").at(-1) ?? head;
}

/** The clauses of `source` in `text` that leave a form out, with the issues cited beside each. */
export function escapes(text: string, source: Source): Escape[] {
  const lines = text.split("\n");
  const opens = (l: string) => l.startsWith(source.predicate + " ") && l.includes("=");
  if (!lines.some(opens)) throw new SourceError(`${source.file} has no clause of \`${source.predicate}\`: has it moved?`);
  const out: Escape[] = [];
  // The issues in the comment that stands directly above the next clause, or above the run it is in.
  let above: number[] = [];
  for (let i = 0; i < lines.length; ) {
    const first = lines[i] ?? "";
    if (first.startsWith("--")) {
      above = [...((lines[i - 1] ?? "").startsWith("--") ? above : []), ...cited(first)];
      i += 1;
      continue;
    }
    // A clause goes on over the indented lines after its first.
    let end = i + 1;
    while (/^\s+\S/.test(lines[end] ?? "")) end += 1;
    const split = lines.slice(i, end).map(parts);
    const code = split.map(([c]) => c).join(" ");
    const eq = code.indexOf(" =");
    const right = code.slice(eq + 2).trim();
    if (opens(first) && right.split(/[\s()[\]]+/).includes(source.escape)) {
      const own = split.flatMap(([, c]) => cited(c));
      out.push({
        file: source.file,
        line: i + 1,
        form: formOf(code.slice(source.predicate.length, eq)),
        partly: right !== source.escape,
        why: source.why,
        issues: own.length > 0 ? own : above,
      });
    } else {
      above = [];
    }
    i = end;
  }
  return out;
}

/** The best state among the issues a clause cites (`none` if it cites none), and what it cites, in words. */
export function judge(e: Escape, state: (issue: number) => State): { state: State | "none"; says: string } {
  if (e.issues.length === 0) return { state: "none", says: "no issue is cited beside it" };
  const each = e.issues.map((n) => ({ n, s: state(n) }));
  const says = each.map(({ n, s }) => (s === "unknown" ? `#${n} (its state not known)` : `#${n} is ${s}`)).join(", ");
  const best = (["open", "unknown", "closed"] as const).find((b) => each.some(({ s }) => s === b)) ?? "unknown";
  return { state: best, says };
}

/** The state of each issue on GitHub; `unknown` where it can't be asked. */
async function states(issues: number[]): Promise<Map<number, State>> {
  const ask = async (n: number): Promise<[number, State]> => {
    try {
      const p = Bun.spawn(["gh", "api", `repos/${REPO}/issues/${n}`, "--jq", ".state"], {
        stdout: "pipe",
        stderr: "ignore",
        timeout: 10_000,
      });
      const s = (await new Response(p.stdout).text()).trim();
      return [n, (await p.exited) === 0 && (s === "open" || s === "closed") ? s : "unknown"];
    } catch {
      return [n, "unknown"];
    }
  };
  return new Map(await Promise.all([...new Set(issues)].map(ask)));
}

const USAGE = "usage: escapes.ts [--all] [--offline] [--root DIR]";

export async function main(argv: string[]): Promise<number> {
  let all = false;
  let offline = false;
  let root = join(import.meta.dir, "..", "..", "..");
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    const dir = argv[i + 1];
    if (a === "--all") all = true;
    else if (a === "--offline") offline = true;
    else if (a === "--root" && dir !== undefined) {
      root = dir;
      i += 1;
    } else {
      const help = a === "-h" || a === "--help";
      (help ? console.log : console.error)(USAGE);
      return help ? 0 : 2;
    }
  }
  const found: Escape[] = [];
  for (const s of SOURCES) {
    try {
      found.push(...escapes(readFileSync(join(root, s.file), "utf8"), s));
    } catch (e) {
      console.error(`error: ${e instanceof Error ? e.message : e}`);
      return 1;
    }
  }
  const known = offline ? new Map<number, State>() : await states(found.flatMap((e) => e.issues));
  const count = { open: 0, unknown: 0, closed: 0, none: 0 };
  for (const e of found) {
    const j = judge(e, (n) => known.get(n) ?? "unknown");
    count[j.state] += 1;
    const warn = j.state === "closed" || j.state === "none";
    if (all || warn) {
      console.log(`${warn ? "warning: " : ""}${e.file}:${e.line}: \`lower-refines\` leaves out ${e.partly ? "part of " : ""}\`${e.form}\` (${e.why}): ${j.says}`);
    }
  }
  const unasked = count.unknown > 0 ? ` (and ${count.unknown} an issue whose state isn't known)` : "";
  console.log(`${found.length} clauses leave a form out of \`lower-refines\`; ${count.open} cite an open issue${unasked}`);
  return 0;
}

if (import.meta.main) process.exit(await main(process.argv.slice(2)));
