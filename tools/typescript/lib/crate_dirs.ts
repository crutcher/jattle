/**
 * Where each crate is (#778; ported from `tools/python/crate_dirs.py`, #829): a crate's name to its
 * directory, wherever under `crates/` it sits. `src/crate_dirs.ts` is its command line;
 * `tools/python/crate_dirs.py` keeps a copy for its Python importers until they are ported.
 *
 * A top-level crate is a package under `crates/` with a `rattle_library` or `rattle_binary` and a `src/`
 * (`crate_size.ts`'s `crates`) that isn't inside another crate's package: `crates/math/nat`. Its name is
 * its directory's last part, which is also its target's. Tools find crates through this module, never
 * by writing `crates/NAME`, so that moving a crate between groups needs no tool to change.
 */
import { join } from "node:path";
import { crates } from "./crate_size.ts";
import { comparePaths, ROOT } from "./toolkit.ts";

/** The top-level crates among `packages` (paths relative to the root): name → directory, by directory. */
export function topLevel(packages: Iterable<string>): Map<string, string> {
  const pk = new Set([...packages].map((p) => p.replace(/\/+$/, "")));
  const out = new Map<string, string>();
  for (const p of [...pk].sort(comparePaths)) {
    const parts = p.split("/");
    if (parts[0] !== "crates") continue;
    if (parts.slice(1).some((_, i) => pk.has(parts.slice(0, i + 1).join("/")))) continue;
    const name = parts.at(-1) ?? "";
    const had = out.get(name);
    if (had !== undefined) throw new Error(`two crates named ${name}: ${had} and ${p}`);
    out.set(name, p);
  }
  return out;
}

const cache = new Map<string, Map<string, string>>();

/** Every top-level crate of the repository (or of another checkout, `root`): name → directory, relative to it. */
export function crateDirs(root: string = ROOT): Map<string, string> {
  let dirs = cache.get(root);
  if (dirs === undefined) {
    dirs = topLevel(crates(root).map((c) => c.pkg));
    cache.set(root, dirs);
  }
  return dirs;
}

export class NoCrate extends Error {}

/** Crate NAME's directory relative to the root: `crates/math/nat`. */
export function cratePath(name: string): string {
  const path = crateDirs().get(name);
  if (path === undefined) throw new NoCrate(`no crate named ${name}`);
  return path;
}

/** Crate NAME's directory, as an absolute path. */
export function crateDir(name: string): string {
  return join(ROOT, cratePath(name));
}

/** A Bazel label in crate NAME's package: `//crates/math/nat:nat`, or `//crates/math/nat:TARGET`. */
export function label(name: string, target?: string): string {
  return `//${cratePath(name)}:${target || name}`;
}
