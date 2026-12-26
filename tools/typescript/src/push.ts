#!/usr/bin/env bun
/**
 * `git push`, refusing to rewrite a branch whose PR a merge lane holds in a batch (#2330).
 *
 *     bun tools/typescript/src/push.ts [GIT PUSH ARGS...]     # checks, then runs `git push ARGS`
 *     bun tools/typescript/src/push.ts --hook REMOTE URL       # the pre-push hook's check (stdin: its refs)
 *
 * A force-push (`--force-with-lease`, `-f`, a `+` refspec, a deletion) to a branch whose open PR carries
 * the `in-batch` label is refused: `merge_queue.ts range --record` puts the label on each PR it picks into
 * a batch, with a comment naming the lane, and `land` or `unhold` takes it off. The lane has tested those
 * commits and lands them as they are. A plain push goes through, with a warning: `land` refuses a PR whose
 * commits changed since assembly. Force-push only through this (AGENT_START.md).
 *
 * `--hook` is the same check for a pre-push hook (`tools/shell/presubmit.sh --install-hook` installs one
 * that runs it), so a bare `git push --force-with-lease` is checked too where the hook is installed.
 * The merge queue's own pushes set `MERGE_QUEUE_PUSH=1`, which skips the check. If GitHub can't be asked,
 * a rewrite is refused, saying so.
 */
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { heldBranches, hookRewrites, isForcePush, pushedBranches, spawnRunner, type OpenPr, type Runner } from "../lib/merge_queue.ts";

const REPO = "crutcher/verne";

/** The open PRs whose head is `branch`, by `gh`; throws if `gh` fails. */
export function openPrsOf(run: Runner, cwd: string, branch: string): OpenPr[] {
  const r = run(["gh", "pr", "list", "-R", REPO, "--head", branch, "--state", "open", "--json", "number,url,labels"], cwd);
  if (r.status !== 0) throw new Error(`gh pr list --head ${branch}: ${(r.stderr + r.stdout).trim()}`);
  return (JSON.parse(r.stdout) as { number: number; url: string; labels: { name: string }[] }[])
    .map(p => ({ number: p.number, url: p.url, labels: p.labels.map(l => l.name) }));
}

/** The refusals for rewriting `branches`, or the error that kept GitHub from being asked. */
export function refusals(run: Runner, cwd: string, branches: string[]): string[] {
  try {
    return heldBranches(branches, b => openPrsOf(run, cwd, b));
  } catch (e) {
    return [`couldn't ask GitHub whether a merge lane holds ${branches.join(", ")}, so the rewrite is refused: ${(e as Error).message}`];
  }
}

/** The command line; `push` runs the real `git push` (tests replace it, and `run` and `stdin`). */
export function main(argv: string[], run: Runner = spawnRunner, cwd = process.cwd(), stdin = () => readFileSync(0, "utf8"),
                     push: (argv: string[]) => number = passThrough): number {
  if (process.env.MERGE_QUEUE_PUSH === "1") return argv[0] === "--hook" ? 0 : push(argv);
  if (argv[0] === "--hook") {
    const rewritten = hookRewrites(stdin(), (a, b) => run(["git", "merge-base", "--is-ancestor", a, b], cwd).status === 0);
    const no = rewritten.length > 0 ? refusals(run, cwd, rewritten) : [];
    for (const l of no) console.error(`push refused: ${l}`);
    return no.length > 0 ? 1 : 0;
  }
  const current = run(["git", "symbolic-ref", "-q", "--short", "HEAD"], cwd).stdout.trim() || null;
  const branches = pushedBranches(argv, current);
  if (isForcePush(argv)) {
    const no = refusals(run, cwd, branches);
    for (const l of no) console.error(`push.ts: refused: ${l}`);
    if (no.length > 0) return 1;
  } else {
    for (const l of refusals(run, cwd, branches)) if (!l.startsWith("couldn't")) console.error(`push.ts: warning: ${l} A push adds commits it didn't test; land will refuse the PR.`);
  }
  return push(argv);
}

function passThrough(argv: string[]): number {
  return spawnSync("git", ["push", ...argv], { stdio: "inherit" }).status ?? 1;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
