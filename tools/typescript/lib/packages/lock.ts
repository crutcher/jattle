/**
 * maston.lock: the exact version and SHA-256 of every AnTT library that a project mounts, its own and those below them.
 * Bazel keeps the like of it for Rattle crates, in MODULE.bazel.lock.
 *
 * The versions follow from maston.toml alone, so what this adds is the hashes: everyone who has the file gets the same
 * bytes, whatever the registry says later.
 */
import { byCodePoint } from "./manifest.ts";
import { checkPackage, checkVersion, isObject, PackagesError } from "./registry.ts";

export const LOCK = "maston.lock";

export interface Locked {
  version: string;
  sha256: string;
}

export function readLock(text: string): Map<string, Locked> {
  const refuse = (why: string) => new PackagesError(`${LOCK} ${why}; if it is damaged, delete it, and \`packages.ts sync\` writes it again`);
  let data: unknown;
  try {
    data = Bun.TOML.parse(text);
  } catch (e) {
    throw refuse(`doesn't parse: ${e instanceof Error ? e.message : String(e)}`);
  }
  if (!isObject(data) || data["format"] !== 1) throw refuse("isn't of a format that this tool reads");
  const packages = data["packages"] ?? {};
  if (!isObject(packages)) throw refuse("has no table of packages");
  return new Map(
    Object.entries(packages).map(([name, it]) => {
      if (!isObject(it) || typeof it["sha256"] !== "string" || !/^[0-9a-f]{64}$/.test(it["sha256"])) throw refuse(`has no hash of ${name}`);
      return [checkPackage(name), { version: checkVersion(it["version"]), sha256: it["sha256"] }];
    }),
  );
}

export function lockText(locked: Map<string, Locked>): string {
  const lines = ["# Written by packages.ts from maston.toml. Commit it, and don't edit it.", "format = 1"];
  for (const [name, it] of [...locked].sort(([a], [b]) => byCodePoint(a, b))) {
    lines.push("", `[packages."${name}"]`, `version = "${it.version}"`, `sha256 = "${it.sha256}"`);
  }
  return lines.join("\n") + "\n";
}

/** Refuses an archive that isn't the one that the lock has for this version. */
export function checkLocked(old: Map<string, Locked>, name: string, found: Locked): void {
  const known = old.get(name);
  if (known?.version === found.version && known.sha256 !== found.sha256) {
    throw new PackagesError(`the registry's ${name} ${found.version} isn't the one in ${LOCK}, and a published version never changes`);
  }
}
