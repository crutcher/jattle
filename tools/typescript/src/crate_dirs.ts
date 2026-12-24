#!/usr/bin/env bun
/**
 * Where each crate is (#778; ported from `tools/python/crate_dirs.py`, #829), for shell and Julia: the
 * module is `lib/crate_dirs.ts`.
 *
 *     bun tools/typescript/src/crate_dirs.ts NAME      the directory of crate NAME, relative to the repository's root
 *     bun tools/typescript/src/crate_dirs.ts --all     every top-level crate: its name, then its directory
 */
import { crateDirs, cratePath, NoCrate } from "../lib/crate_dirs.ts";

const USAGE = "    bun tools/typescript/src/crate_dirs.ts NAME      the directory of crate NAME, relative to the repository's root";

export function main(argv: string[]): number {
  if (argv.length === 1 && argv[0] === "--all") {
    for (const [name, path] of [...crateDirs()].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))) console.log(`${name} ${path}`);
    return 0;
  }
  if (argv.length !== 1) {
    console.error(USAGE);
    return 2;
  }
  try {
    console.log(cratePath(argv[0] ?? ""));
  } catch (e) {
    if (e instanceof NoCrate) {
      console.error(`error: ${e.message}`);
      return 1;
    }
    throw e;
  }
  return 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
