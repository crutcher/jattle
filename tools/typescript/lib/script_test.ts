/**
 * Testing a shell script from TypeScript (#2005; what `tools/python/*_test.py` did with `subprocess` and
 * `tempfile`): a scratch tree to hold stand-in commands and a home, and one run of a script with a
 * given environment, its output read whole even when it is killed at a time limit.
 *
 *     const tree = new ScratchTree();            // a fresh directory under the system's temp folder
 *     tree.tool("bin/git", "#!/bin/sh\necho x\n");  // a stand-in command, executable
 *     const run = runScript([SCRIPT, "--json"], { env: environment({ PATH: tree.path("bin") }) });
 *     tree.remove();
 *
 * The output goes through files, not pipes, so a child the script leaves behind (a `sleep` in a wait
 * loop) can't hold the run open after the time limit kills the script, as Python's `subprocess.run`
 * with `timeout` doesn't wait for one either.
 */
import { closeSync, chmodSync, mkdirSync, mkdtempSync, openSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

/** A directory of its own for one test, removed with `remove()`. */
export class ScratchTree {
  readonly dir: string;

  constructor(prefix = "script-test-") {
    this.dir = mkdtempSync(join(tmpdir(), prefix));
  }

  /** A path inside the tree. */
  path(...parts: string[]): string {
    return join(this.dir, ...parts);
  }

  /** Writes a file at `rel` (its folders made as needed), and returns its path. */
  write(rel: string, text: string): string {
    const path = this.path(rel);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, text);
    return path;
  }

  /** Writes an executable file: a stand-in command. */
  tool(rel: string, text: string): string {
    const path = this.write(rel, text);
    chmodSync(path, 0o755);
    return path;
  }

  /** A symbolic link at `rel` to `target`. */
  link(rel: string, target: string): string {
    const path = this.path(rel);
    mkdirSync(dirname(path), { recursive: true });
    symlinkSync(target, path);
    return path;
  }

  /** Makes directories inside the tree, and returns the first's path. */
  mkdir(...rels: string[]): string {
    for (const rel of rels) mkdirSync(this.path(rel), { recursive: true });
    return this.path(rels[0] ?? "");
  }

  remove(): void {
    rmSync(this.dir, { recursive: true, force: true });
  }
}

/**
 * This process's environment without the names `drop` matches, with `set` over it: Python's
 * `{k: v for k, v in os.environ.items() if …}` then `env.update(…)`.
 */
export function environment(set: Record<string, string> = {}, drop: (name: string) => boolean = () => false): Record<string, string> {
  const env: Record<string, string> = {};
  for (const [k, v] of Object.entries(process.env)) if (v !== undefined && !drop(k)) env[k] = v;
  return Object.assign(env, set);
}

/** A script's run: its exit status (null if a signal ended it), its output, and whether the time limit ended it. */
export interface ScriptRun {
  status: number | null;
  stdout: string;
  stderr: string;
  timedOut: boolean;
}

/**
 * Runs `argv` to its end, or until `timeoutMs` passes (then SIGKILL, as Python's `subprocess.run`
 * sends), with no input, and the environment `env` (this process's by default).
 */
export function runScript(argv: string[], opts: { env?: Record<string, string>; timeoutMs?: number; cwd?: string } = {}): ScriptRun {
  const out = mkdtempSync(join(tmpdir(), "script-run-"));
  try {
    const fds = [openSync(join(out, "stdout"), "w"), openSync(join(out, "stderr"), "w")];
    let done: ReturnType<typeof spawnSync>;
    try {
      done = spawnSync(argv[0] as string, argv.slice(1), {
        stdio: ["ignore", fds[0], fds[1]],
        env: opts.env ?? environment(),
        cwd: opts.cwd,
        timeout: opts.timeoutMs,
        killSignal: "SIGKILL",
      });
    } finally {
      for (const fd of fds) closeSync(fd as number);
    }
    if (done.error && (done.error as NodeJS.ErrnoException).code !== "ETIMEDOUT") throw done.error;
    return {
      status: done.status,
      stdout: readFileSync(join(out, "stdout"), "utf8"),
      stderr: readFileSync(join(out, "stderr"), "utf8"),
      timedOut: (done.error as NodeJS.ErrnoException | undefined)?.code === "ETIMEDOUT",
    };
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
}
