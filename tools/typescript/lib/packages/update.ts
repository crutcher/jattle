/** `update`: newer versions of what a project depends on, as Julia's `up` finds them. */
import { existsSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import {
  type Context,
  isFile,
  isPackage,
  moduleDependencies,
  moduleWithDependency,
  PROJECT,
  readText,
  syncAny,
  type Table,
  theoriesOf,
  tomlWithDependency,
  writtenByMaston,
} from "./consumer.ts";
import { compareVersions, isCompatible, moduleName, parse } from "./manifest.ts";
import { checkPackage, Client, isObject, type Json, type PackageInfo, PackagesError, type Version } from "./registry.ts";

/** The newest version that can replace this one, or itself. A yanked or failed one can't, nor can a prerelease. */
export function newest(info: PackageInfo, version: string, breaking: boolean): string {
  const usable = info.versions.filter((v) => !v["yanked"] && v["verdict"] !== "failed" && !v.version.includes("-")).map((v) => v.version);
  return usable.filter((v) => breaking || isCompatible(version, v)).reduce((best, v) => (compareVersions(v, best) > 0 ? v : best), version);
}

/**
 * What a dependent's proofs and code read of a version, as hashes, if `verify` has found them. Those of two versions
 * that were made by different compilers say nothing about each other.
 */
function seen(entry: Version | undefined): string | undefined {
  const record: Json = isObject(entry?.["record"]) ? entry["record"] : {};
  const hashes = (entry?.["kind"] === "theory" ? ["interface_sha256"] : ["contracts_sha256", "interface_sha256"]).map((it) => record[it]);
  return hashes.every((it) => typeof it === "string" && it) ? JSON.stringify([record["rattle"], ...hashes]) : undefined;
}

/** Whether both show dependents the same, or undefined if nobody knows. */
export function showsTheSame(info: PackageInfo, a: string, b: string): boolean | undefined {
  const [one, other] = [a, b].map((version) => info.versions.find((v) => v.version === version));
  const [x, y] = [seen(one), seen(other)];
  return x === undefined || y === undefined || one?.["rattle"] !== other?.["rattle"] ? undefined : x === y;
}

export async function update(ctx: Context, registry: string, only: string | undefined, options: { breaking?: boolean; rattle?: string } = {}): Promise<void> {
  if (only !== undefined) checkPackage(only);
  const [tomlFile, moduleFile] = [join(ctx.cwd, "maston.toml"), join(ctx.cwd, "MODULE.bazel")];
  const inToml = isFile(tomlFile);
  if (!inToml && !isFile(moduleFile)) throw new PackagesError("there is no maston.toml or MODULE.bazel here");
  const file = inToml ? tomlFile : moduleFile;
  const old = readText(file);

  const listed: [string, string, Table | undefined][] = [];
  const list = (table: Table | undefined, all: Iterable<[string, string]>) => {
    for (const [name, version] of all) listed.push([name, version, table]);
  };
  if (!inToml) list(undefined, moduleDependencies(old));
  else if (!isPackage(old)) list("theories", theoriesOf(old));
  else {
    const m = parse(old);
    list("dependencies", Object.entries(m.dependencies));
    list("test-dependencies", Object.entries(m.testDependencies));
    list("theories", Object.entries(m.theories));
  }
  const chosen = listed.filter(([name]) => only === undefined || name === only);
  if (only !== undefined && !chosen.length) throw new PackagesError(`nothing here depends on ${only}`);

  const client = new Client(registry);
  let text = old;
  for (const [name, version, table] of chosen) {
    const info = await client.package(name);
    const next = newest(info, version, Boolean(options.breaking));
    const last = newest(info, version, true);
    if (next !== version) {
      text = table ? tomlWithDependency(text, name, next, table) : moduleWithDependency(text, moduleName(name), next);
      const same = showsTheSame(info, version, next);
      const what = same === undefined ? "" : same ? ": what your proofs read of it is the same" : ": what your proofs read of it has changed";
      ctx.out(`${name} ${version} -> ${next}${what}`);
    }
    if (last !== next) ctx.out(`${name} has ${last}, which may not be compatible with ${next}; --breaking takes it`);
  }
  if (text === old) {
    ctx.out("nothing to update");
    return;
  }
  writeFileSync(file, text);
  try {
    if (inToml && (existsSync(join(ctx.cwd, PROJECT)) || writtenByMaston(moduleFile))) await syncAny(ctx, client.registry, ".", options.rattle);
  } catch (e) {
    writeFileSync(file, old);
    throw e;
  }
}
