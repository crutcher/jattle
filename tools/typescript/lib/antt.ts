/**
 * AnTT, standalone (#829; ported from `tools/python/toolkit.py`'s `spec_project`, `antt_binary` and
 * `antt_nf`, deleted with their last user, #1889): normal forms in `tools/shell/spec_check.sh`'s project.
 *
 * `anttNf` writes the project's `src/Try.antt` and runs `antt nf` on each name, with the project locked
 * meanwhile, so two tools running at once queue instead of overwriting each other's `Try.antt`. The lock
 * is `flock(2)` on the project's `Try.lock`, the one the Python tools took with `fcntl.flock`; Bun has no
 * `flock` of its own, so the critical section runs under `/usr/bin/flock` (util-linux), and any tool
 * that takes the same lock queues with these.
 */
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { ROOT } from "./toolkit.ts";

/** The standalone AnTT project that spec_check.sh sets up: `SPEC_PROJECT`, or build/specdev. */
export const specProject = () => process.env.SPEC_PROJECT ?? join(ROOT, "build", "specdev");

/** The Rattle checkout: `RATTLE`, or ../rattle beside this repository. */
const rattleCheckout = () => process.env.RATTLE ?? join(dirname(ROOT), "rattle");

/** The `antt` that Rattle's build made (`RATTLE`, or ../rattle beside this repository). */
export function anttBinary(): string {
  return join(rattleCheckout(), "rattle", "build", "cargo", "x86_64-unknown-linux-musl", "release", "antt");
}

/** AnTT's `lib/`, which holds its `std` and `native` libraries, in the same checkout (spec_check.sh mounts them). */
export const anttLib = () => join(rattleCheckout(), "antt", "lib");

export class AnttError extends Error {}

/** util-linux's flock(1): `flock FILE COMMAND...` runs the command holding flock(2) on FILE. */
const FLOCK = "/usr/bin/flock";

// Under the lock: the module from standard input into src/Try.antt, then `antt nf` on each name, each
// run's stdout, stderr and status into the output directory, stopping at the first that fails.
const SECTION = [
  'out=$1; antt=$2; shift 2',
  "cat > src/Try.antt",
  "i=0",
  'for name in "$@"; do',
  '  status=0; "$antt" nf src/Try.antt "$name" > "$out/$i.out" 2> "$out/$i.err" || status=$?',
  '  echo $status > "$out/$i.status"',
  '  [ $status = 0 ] || exit 0',
  "  i=$((i + 1))",
  "done",
].join("\n");

/**
 * Each name's normal form, in the module `lines` make: written as the project's `src/Try.antt` and
 * evaluated with `antt nf`. A run that fails is an AnttError with its stdout and stderr.
 */
export function anttNf(lines: string[], names: string[]): string[] {
  const project = specProject();
  const out = mkdtempSync(join(tmpdir(), "antt_nf-"));
  try {
    const run = spawnSync(FLOCK, [join(project, "Try.lock"), "sh", "-c", SECTION, "sh", out, anttBinary(), ...names], {
      cwd: project,
      input: lines.join("\n"),
      env: { ...process.env, ANTT_CACHE_DIR: join(project, "cache") },
      encoding: "utf8",
    });
    if (run.error !== undefined || run.status !== 0) throw new Error(`flock failed (${run.status}): ${run.error?.message ?? run.stderr}`);
    const outs: string[] = [];
    for (let i = 0; i < names.length; i++) {
      const text = (f: string) => readFileSync(join(out, `${i}.${f}`), "utf8").replace(/\r\n?/g, "\n");
      if (text("status").trim() !== "0") throw new AnttError(text("out") + text("err"));
      outs.push(text("out"));
    }
    return outs;
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
}
