/**
 * Plant bugs safely, and see each one caught (#650; ported from `tools/python/plant.py`, #2116; the
 * library is `lib/plant.ts`). This comment's text from "A plant is" on is the command's `--help`.
 */
import { readFileSync } from "node:fs";
import { Interrupted, PlantError, restoreKilled, run, type Spec } from "../lib/plant.ts";
import { writeErr, writeOut } from "../lib/output.ts";
import { pyRepr } from "../lib/pyrepr.ts";
import { ROOT } from "../lib/toolkit.ts";

export const DOC = `Plant bugs safely, and see each one caught (#650).

A plant is a named set of edits (a file, text that occurs in it exactly once, and its replacement)
and a check: a command that should fail, or print a match of \`caught_if\`, while the plant is in.
Each plant is put in, checked, and taken out. The files are restored from backups taken first, and
each is compared with its backup byte for byte.

    bun tools/typescript/src/plant.ts PLANTS.json                 every plant in the file
    bun tools/typescript/src/plant.ts PLANTS.json --only NAME     one of them
    bun tools/typescript/src/plant.ts --file F --old TEXT --new TEXT -- CMD ...    one plant, given inline
    bun tools/typescript/src/plant.ts --restore                   put back the files of a run that was killed

PLANTS.json:

    {"check": "bazel build //crates/verne/types",       the command, run in the repository's root
     "caught_if": "[1-9][0-9]* differ",           optional: a regex its output must match;
                                                  without it, the command must exit non-zero
     "plants": [{"name": "...", "edits": [{"file": "crates/...", "old": "...", "new": "..."}],
                 "check": "...", "caught_if": "..."}]}       (a plant's own check, optional)

Why a tool: docs/PITFALLS.md records four ways ad-hoc planting went wrong. Backups named by base name
clobbered one another, and \`git checkout FILE\` dropped work. A restored \`.py\` ran as the plant
from its bytecode. Two runs at once restored each other's plants into a commit. So:
- **One run at a time:** \`build/plant.lock\` holds the running tool's pid, and a second run refuses
  while that process is alive.
- **The backups:** the lock also names them, kept by full path in a fresh directory, so that
  \`--restore\` can put a killed run's files back. SIGINT and SIGTERM restore before exiting; only
  \`kill -9\` needs \`--restore\`.
- **After restoring a \`.py\`,** the tool deletes the \`__pycache__\` beside it.`;

// The command line, as Python's argparse showed plant.py's (80 columns; `plant.ts` is as long as `plant.py`).
const USAGE = `usage: plant.ts [-h] [--only ONLY] [--file FILE] [--old OLD] [--new NEW]
                [--caught-if CAUGHT_IF] [--restore]
                [plants]
`;
const OPTIONS = `positional arguments:
  plants                a JSON file of plants

options:
  -h, --help            show this help message and exit
  --only ONLY           only the plant of this name
  --file FILE           one plant, inline: the file
  --old OLD             the text to plant over (occurring once)
  --new NEW             what to put in its place
  --caught-if CAUGHT_IF
                        a regex the check's output must match to count as
                        caught
  --restore             put back the files of a killed run`;
const EPILOG = "An inline plant's check command follows `--`: bun tools/typescript/src/plant.ts --file F --old A --new B -- CMD ...";
export const HELP = `${USAGE}\n${DOC}\n\n${OPTIONS}\n\n${EPILOG}\n`;

/** An argparse error: the usage and the message, to stderr, and status 2. */
class UsageError extends Error {}

type Args = { plants: string | null; only: string | null; file: string | null; old: string | null; new: string | null; caughtIf: string | null; restore: boolean };

const VALUED: Record<string, keyof Args> = { "--only": "only", "--file": "file", "--old": "old", "--new": "new", "--caught-if": "caughtIf" };
const ALL = ["-h", "--help", "--only", "--file", "--old", "--new", "--caught-if", "--restore"];

/** An argument that argparse takes for an option, and which; `null` for a positional, `"?"` for an unknown option. */
function optionOf(arg: string): { name: string; explicit: string | null } | "?" | null {
  if (arg === "" || arg[0] !== "-") return null;
  if (ALL.includes(arg)) return { name: arg, explicit: null };
  if (arg.length === 1) return null;
  const eq = arg.indexOf("=");
  const [name, explicit] = eq >= 0 ? [arg.slice(0, eq), arg.slice(eq + 1)] : [arg, null];
  if (ALL.includes(name)) return { name, explicit };
  if (name.startsWith("--")) {
    const matches = ALL.filter((o) => o.startsWith("--") && o.startsWith(name));
    if (matches.length > 1) throw new UsageError(`ambiguous option: ${name} could match ${matches.join(", ")}`);
    if (matches.length === 1) return { name: matches[0] as string, explicit };
  }
  if (/^-\d+$|^-\d*\.\d+$/.test(arg)) return null;
  if (arg.includes(" ")) return null;
  return "?";
}

/** argparse's reading of plant.py's options; `"help"` when -h comes first. */
function parse(argv: string[]): Args | "help" {
  const a: Args = { plants: null, only: null, file: null, old: null, new: null, caughtIf: null, restore: false };
  const extras: string[] = [];
  let i = 0;
  while (i < argv.length) {
    const arg = argv[i] as string;
    const opt = optionOf(arg);
    i++;
    if (opt === null) {
      if (a.plants === null) a.plants = arg;
      else extras.push(arg);
    } else if (opt === "?") extras.push(arg);
    else if (opt.name === "-h" || opt.name === "--help") {
      if (opt.explicit !== null) throw new UsageError(`argument -h/--help: ignored explicit argument ${pyRepr(opt.explicit)}`);
      return "help";
    } else if (opt.name === "--restore") {
      if (opt.explicit !== null) throw new UsageError(`argument --restore: ignored explicit argument ${pyRepr(opt.explicit)}`);
      a.restore = true;
    } else {
      const key = VALUED[opt.name] as keyof Args;
      let value = opt.explicit;
      if (value === null) {
        const next = argv[i];
        if (next === undefined || optionOf(next) !== null) throw new UsageError(`argument ${opt.name}: expected one argument`);
        value = next;
        i++;
      }
      (a as Record<string, unknown>)[key] = value;
    }
  }
  if (extras.length > 0) throw new UsageError(`unrecognized arguments: ${extras.join(" ")}`);
  return a;
}

const head = (s: string, n: number) => [...s].slice(0, n).join("");

/** The command; returns its exit status. `root` is the repository's root (a test's scratch root). */
export async function main(argvIn: string[], root: string = ROOT): Promise<number> {
  // The check command follows `--`, whole: split it off first, or the optional positional takes its first word.
  let argv = argvIn;
  let cmd: string[] = [];
  const dash = argv.indexOf("--");
  if (dash >= 0) {
    cmd = argv.slice(dash + 1);
    argv = argv.slice(0, dash);
  }
  let a: Args | "help";
  try {
    a = parse(argv);
  } catch (e) {
    if (!(e instanceof UsageError)) throw e;
    writeErr(`${USAGE}plant.ts: error: ${e.message}\n`);
    return 2;
  }
  if (a === "help") {
    writeOut(HELP);
    return 0;
  }
  try {
    if (a.restore) {
      writeOut(`${restoreKilled(root)}\n`);
      return 0;
    }
    let spec: Spec;
    if (a.file) {
      if (!(a.old && a.new !== null && cmd.length > 0)) throw new PlantError("an inline plant needs --old, --new and -- CMD");
      spec = {
        check: cmd.join(" "),
        caught_if: a.caughtIf,
        plants: [{ name: `${a.file}: ${pyRepr(head(a.old, 40))}`, edits: [{ file: a.file, old: a.old, new: a.new }] }],
      };
    } else if (a.plants) {
      spec = JSON.parse(readFileSync(a.plants, "utf8")) as Spec;
    } else {
      writeErr(`${USAGE}plant.ts: error: give a plants file, an inline plant, or --restore\n`);
      return 2;
    }
    const results = await run(root, spec, a.only);
    return results.every(([, ok]) => ok) ? 0 : 1;
  } catch (e) {
    if (e instanceof PlantError) {
      writeErr(`plant: ${e.message}\n`);
      return 2;
    }
    if (e instanceof Interrupted) {
      writeErr("plant: interrupted; every file restored\n");
      return 130;
    }
    throw e;
  }
}

if (import.meta.main) process.exit(await main(process.argv.slice(2)));
