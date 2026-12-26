// Tests of the batch holds and the push guard (#2330): lib/merge_queue.ts's `hold`, `isForcePush`,
// `pushedBranches`, `hookRewrites` and `heldBranches`, src/push.ts, and the pre-push hook that
// tools/shell/presubmit.sh installs, run on a fixture repository with a stand-in `gh`.
import { afterAll, expect, test } from "bun:test";
import { readFileSync, rmSync, symlinkSync } from "node:fs";
import { join } from "node:path";
import { heldBranches, hold, hookRewrites, IN_BATCH, isForcePush, pushedBranches, spawnRunner, type OpenPr, type Runner } from "../lib/merge_queue.ts";
import { ROOT } from "../lib/toolkit.ts";
import { environment, runScript, ScratchTree } from "../lib/script_test.ts";
import { main } from "./push.ts";

const trees: ScratchTree[] = [];
afterAll(() => { for (const t of trees) t.remove(); });

/** A fake `gh`: each PR's labels by number, kept as `hold` changes them; the calls made. */
function fakeGh(labels: Map<number, Set<string>>, heads: Map<string, number> = new Map()): Runner & { calls: string[] } {
  const calls: string[] = [];
  const run: Runner = (cmd) => {
    calls.push(cmd.join(" "));
    const ok = (stdout = "") => ({ status: 0, stdout, stderr: "" });
    if (cmd[0] === "git" && cmd[1] === "symbolic-ref") return ok("crutcher/a469d9/x\n");
    if (cmd[0] !== "gh") return { status: 1, stdout: "", stderr: "not faked" };
    if (cmd[1] === "pr" && cmd[2] === "list") {
      const n = heads.get(cmd[cmd.indexOf("--head") + 1]!);
      return ok(JSON.stringify(n === undefined ? [] : [{ number: n, url: `p/${n}`, labels: [...labels.get(n) ?? []].map(name => ({ name })) }]));
    }
    const path = cmd.find(a => a.startsWith("repos/"))!;
    const m = /issues\/(\d+)\/(labels|comments)(?:\/(.+))?$/.exec(path);
    if (!m) return ok();
    const n = Number(m[1]);
    if (m[2] === "labels" && cmd.includes("POST")) labels.set(n, new Set([...labels.get(n) ?? [], IN_BATCH]));
    if (m[2] === "labels" && cmd.includes("DELETE")) {
      if (!labels.get(n)?.delete(m[3]!)) return { status: 1, stdout: "", stderr: "gh: Label does not exist (HTTP 404)" };
    }
    return ok();
  };
  return Object.assign(run, { calls });
}

test("a replayed batch: range --record holds each PR, land and unhold let go (#2330)", () => {
  const labels = new Map<number, Set<string>>([[1, new Set(["handoff"])], [2, new Set(["handoff"])]]);
  const gh = fakeGh(labels);
  for (const pr of [1, 2]) expect(hold(gh, ".", "o/r", pr, true, "L1")).toBeNull();
  expect([...labels.get(1)!].sort()).toEqual(["handoff", IN_BATCH]);
  expect(gh.calls.filter(c => c.includes("/comments")).length).toBe(2);
  expect(gh.calls.find(c => c.includes("/comments"))).toContain("merge lane `L1`");
  // #1 lands, and its hold ends; #2 is bounced by unhold. A second unhold is no error.
  expect(hold(gh, ".", "o/r", 1, false)).toBeNull();
  expect(hold(gh, ".", "o/r", 2, false)).toBeNull();
  expect(hold(gh, ".", "o/r", 2, false)).toBeNull();
  expect([...labels.get(1)!, ...labels.get(2)!]).toEqual(["handoff", "handoff"]);
});

test("which pushes rewrite a branch, and which branches they push", () => {
  for (const a of [["--force-with-lease"], ["--force-with-lease=x:abc", "origin", "x"], ["-f"], ["-uf"], ["--force"],
    ["origin", "+x"], ["origin", ":x"], ["--delete", "origin", "x"], ["-d", "origin", "x"], ["--mirror"]]) {
    expect(isForcePush(a)).toBe(true);
  }
  for (const a of [[], ["-u", "origin", "HEAD"], ["-q"], ["origin", "x:y"], ["-o", "+ci.skip", "origin", "x"]]) expect(isForcePush(a)).toBe(false);
  expect(pushedBranches([], "cur")).toEqual(["cur"]);
  expect(pushedBranches(["-q", "-u", "origin", "HEAD"], "cur")).toEqual(["cur"]);
  expect(pushedBranches(["origin", "HEAD:refs/heads/b", "+c", "d:e", ":gone"], "cur")).toEqual(["b", "c", "e", "gone"]);
  expect(pushedBranches(["--repo", "origin", "-o", "x", "origin", "f"], null)).toEqual(["f"]);
});

test("a pre-push hook's input: a deletion or an update that isn't a fast-forward rewrites", () => {
  const z = "0".repeat(40), a = "a".repeat(40), b = "b".repeat(40), c = "c".repeat(40);
  const input = [`refs/heads/ff ${b} refs/heads/ff ${a}`, `refs/heads/rw ${c} refs/heads/rw ${a}`,
    `refs/heads/new ${b} refs/heads/new ${z}`, `(delete) ${z} refs/heads/del ${a}`, `v1 ${b} refs/tags/v1 ${a}`].join("\n");
  expect(hookRewrites(input, (older, newer) => older === a && newer === b)).toEqual(["rw", "del"]);
});

test("only a PR labelled in-batch holds its branch", () => {
  const prs: Record<string, OpenPr[]> = { held: [{ number: 7, url: "u/7", labels: ["handoff", IN_BATCH] }], free: [{ number: 8, url: "u/8", labels: ["handoff"] }] };
  const no = heldBranches(["held", "free", "none"], b => prs[b] ?? []);
  expect(no.length).toBe(1);
  expect(no[0]).toContain("held: #7 (u/7) is in a merge batch");
});

test("push.ts refuses a force-push to a held branch, warns on a plain push, and lets the queue through", () => {
  const labels = new Map([[5, new Set([IN_BATCH])]]);
  const gh = fakeGh(labels, new Map([["crutcher/a469d9/x", 5]]));
  const pushed: string[][] = [];
  const push = (argv: string[]) => { pushed.push(argv); return 0; };
  const err: string[] = [];
  const saved = console.error;
  console.error = (l: string) => { err.push(l); };
  try {
    expect(main(["--force-with-lease"], gh, ".", () => "", push)).toBe(1);
    expect(err.join("\n")).toContain("refused: crutcher/a469d9/x: #5");
    expect(pushed).toEqual([]);
    expect(main(["-q"], gh, ".", () => "", push)).toBe(0);
    expect(err.join("\n")).toContain("warning: crutcher/a469d9/x: #5");
    process.env.MERGE_QUEUE_PUSH = "1";
    expect(main(["-f"], gh, ".", () => "", push)).toBe(0);
    delete process.env.MERGE_QUEUE_PUSH;
    labels.get(5)!.delete(IN_BATCH);
    expect(main(["--force-with-lease"], gh, ".", () => "", push)).toBe(0);
    expect(pushed).toEqual([["-q"], ["-f"], ["--force-with-lease"]]);
    // GitHub can't be asked: the rewrite is refused.
    expect(main(["-f"], ((cmd: string[]) => cmd[0] === "gh" ? { status: 1, stdout: "", stderr: "API rate limit" } : gh(cmd, ".")) as Runner, ".", () => "", push)).toBe(1);
  } finally {
    console.error = saved;
    delete process.env.MERGE_QUEUE_PUSH;
  }
});

test("the installed pre-push hook refuses a bare force-push to a held branch, and lets others by", () => {
  const tree = new ScratchTree("push-hook-");
  trees.push(tree);
  const sh = (cwd: string, ...cmd: string[]) => {
    const r = spawnRunner(cmd, cwd);
    if (r.status !== 0) throw new Error(`${cmd.join(" ")}: ${r.stderr}`);
    return r.stdout.trim();
  };
  const origin = tree.mkdir("origin.git"), work = tree.path("work");
  sh(origin, "git", "init", "-q", "--bare", "-b", "main");
  sh(tree.dir, "git", "clone", "-q", origin, work);
  const g = (...a: string[]) => sh(work, "git", "-c", "user.name=t", "-c", "user.email=t@t", ...a);
  g("commit", "-q", "--allow-empty", "-m", "one");
  g("push", "-q", "origin", "HEAD:main");
  for (const b of ["held", "free"]) { g("switch", "-q", "-c", b); g("commit", "-q", "--allow-empty", "-m", b); g("push", "-q", "-u", "origin", b); }
  // The hook as presubmit.sh writes it, run from a clone whose tools/ is this checkout's.
  const script = readFileSync(join(ROOT, "tools/shell/presubmit.sh"), "utf8");
  const hook = script.slice(script.indexOf("<<'EOF'\n") + 8, script.indexOf("\nEOF\n", script.indexOf("<<'EOF'\n")) + 1);
  expect(hook).toContain("push.ts\" --hook");
  tree.tool("work/.git/hooks/pre-push", hook);
  symlinkSync(join(ROOT, "tools"), join(work, "tools"));
  tree.tool("bin/gh", `#!/bin/sh\ncase "$*" in *"--head held"*) echo '[{"number":9,"url":"p/9","labels":[{"name":"${IN_BATCH}"}]}]';; *) echo '[]';; esac\n`);
  const env = environment({ PATH: `${tree.path("bin")}:${process.env.PATH}` }, k => k === "MERGE_QUEUE_PUSH");
  const push = (branch: string, ...flags: string[]) => {
    g("switch", "-q", branch);
    g("commit", "-q", "--amend", "--allow-empty", "-m", `${branch} again`);
    return runScript(["git", "push", ...flags, "origin", branch], { env, cwd: work });
  };
  const refused = push("held", "--force-with-lease");
  expect(refused.status).not.toBe(0);
  expect(refused.stderr).toContain("held: #9 (p/9) is in a merge batch");
  expect(push("free", "--force-with-lease").status).toBe(0);
  // A fast-forward to the held branch isn't a rewrite: the hook lets it by (land's patch-id check sees it).
  g("switch", "-q", "held");
  g("reset", "-q", "--hard", "origin/held");
  g("commit", "-q", "--allow-empty", "-m", "a fast-forward");
  expect(runScript(["git", "push", "origin", "held"], { env, cwd: work }).status).toBe(0);
  rmSync(join(work, "tools"));
});
