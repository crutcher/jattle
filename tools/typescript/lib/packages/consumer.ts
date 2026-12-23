/** `add`, `sync` and `new`: the commands of a folder that uses or starts a package. */
import {
  existsSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, resolve } from "node:path";
import { ArchiveError, read, sha256 } from "./archive.ts";
import { checkLocked, LOCK, type Locked, lockText, readLock } from "./lock.ts";
import {
  anttProject,
  buildBazel,
  compareVersions,
  crateName,
  libraryName,
  manifest,
  type Manifest,
  moduleBazel,
  moduleName,
  parse,
  projectText,
  RESERVED_SCOPES,
  RULES_VERSION,
  scopeOf,
  toToml,
} from "./manifest.ts";
import {
  checkPackage,
  checkUrl,
  checkVersion,
  clean,
  Client,
  ClientError,
  defaultVersion,
  isObject,
  type Json,
  PackagesError,
  splitSpec,
  versionEntry,
} from "./registry.ts";

const BCR = "https://bcr.bazel.build";
export const GENERATED_HEADER = "# Written by `maston sync` from maston.toml. Don't edit.\n";
const OVERRIDE = /local_path_override\(\s*module_name\s*=\s*"rattle",\s*path\s*=\s*("(?:[^"\\\n]|\\.)*")/;
const BAZEL_DEP = /^bazel_dep\s*\([^()]*\)/gm;

/** Where a command runs, and where it says what it did. */
export interface Context {
  cwd: string;
  env: Record<string, string | undefined>;
  out: (line: string) => void;
  err: (line: string) => void;
}

export const warn = (ctx: Context, message: string) => ctx.err(`packages: warning: ${message}`);

/** `~` and `~/...` as the user's home folder; anything else as it is. */
export function expandUser(ctx: Context, path: string): string {
  const home = ctx.env["HOME"];
  return home && (path === "~" || path.startsWith("~/")) ? home + path.slice(1) : path;
}

export const isFile = (path: string) => existsSync(path) && statSync(path).isFile();

/** A file's text, which has to be UTF-8, with `\n` line ends. */
export function readText(path: string): string {
  return new TextDecoder("utf-8", { fatal: true }).decode(readFileSync(path)).replace(/\r\n?/g, "\n");
}

function lines(text: string): string[] {
  const all = text.split(/\r\n|\r|\n/);
  if (all.at(-1) === "") all.pop();
  return all;
}

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

// Rattle's folder and commit

/** The path of `common --override_module=rattle=PATH` in ./user.bazelrc, or "". */
function userOverride(ctx: Context): string {
  const file = join(ctx.cwd, "user.bazelrc");
  if (!isFile(file)) return "";
  let found = "";
  for (const line of lines(readText(file))) {
    const m = /^\s*common\s(?:.*\s)?--override_module=rattle=(\S+)/.exec(line);
    if (m?.[1]) found = m[1].replace("%workspace%", ctx.cwd);
  }
  return found;
}

/** The folder with Rattle's MODULE.bazel. */
export function rattlePath(ctx: Context, given?: string): string {
  const chosen = given || ctx.env["RATTLE"] || userOverride(ctx) || "../rattle/rattle";
  const path = resolve(ctx.cwd, expandUser(ctx, chosen));
  if (!isFile(join(path, "MODULE.bazel"))) {
    throw new PackagesError(`${path} has no MODULE.bazel; give Rattle's folder with --rattle or $RATTLE`);
  }
  return path;
}

export function rattleCommit(path: string): string {
  const result = Bun.spawnSync(["git", "-C", path, "rev-parse", "HEAD"], { stdout: "pipe", stderr: "pipe" });
  const commit = result.stdout.toString().trim();
  if (result.exitCode !== 0 || !/^[0-9a-f]{40}$/.test(commit)) {
    throw new PackagesError(`can't tell which commit of Rattle ${path} is at`);
  }
  return commit;
}

// Files

/** Adds the registry lines that are missing, maston's before any other. */
export function bazelrcWithRegistry(text: string, registry: string): string {
  const all = lines(text);
  const maston = `--registry=${registry}/bazel`;
  const comment = (line: string) => line.trimStart().startsWith("#");
  const uses = (line: string) => line.includes("--registry=") && !comment(line);
  const first = all.findIndex(uses);
  if (!all.some((line) => uses(line) && line.split(/\s+/).includes(maston))) {
    all.splice(first >= 0 ? first : all.length, 0, `common ${maston}`);
  }
  const bcr = new RegExp(String.raw`--registry=${escape(BCR)}/?(\s|$)`);
  if (!all.some((line) => !comment(line) && bcr.test(line))) {
    all.splice(all.reduce((last, line, i) => (uses(line) ? i : last), -1) + 1, 0, `common --registry=${BCR}`);
  }
  return all.join("\n") + "\n";
}

function ensureBazelrc(folder: string, registry: string): void {
  const file = join(folder, ".bazelrc");
  const old = isFile(file) ? readText(file) : "";
  const next = bazelrcWithRegistry(old, registry);
  if (next !== old) writeFileSync(file, next);
}

export function readManifest(ctx: Context, folder: string): Manifest {
  const file = join(folder, "maston.toml");
  if (!isFile(resolve(ctx.cwd, file))) throw new PackagesError(`there is no ${file}`);
  return parse(readText(resolve(ctx.cwd, file)));
}

export const writtenByMaston = (file: string) => isFile(file) && readText(file).startsWith(GENERATED_HEADER);

/** Writes MODULE.bazel and BUILD.bazel from maston.toml, unless someone else wrote those that are there. */
export function syncFolder(ctx: Context, folder: string, rattle?: string): Manifest {
  const m = readManifest(ctx, folder);
  if (m.kind !== "library") throw new PackagesError(`a ${m.kind} has no use for Bazel files of its own`);
  const [moduleFile, buildFile] = ["MODULE.bazel", "BUILD.bazel"].map((name) => resolve(ctx.cwd, folder, name)) as [string, string];
  for (const file of [moduleFile, buildFile]) {
    if (existsSync(file) && !writtenByMaston(file)) {
      throw new PackagesError(`${file} wasn't written by maston, so it stays; move it away to let \`packages.ts sync\` write it`);
    }
  }
  const before = !rattle && isFile(moduleFile) ? OVERRIDE.exec(readText(moduleFile))?.[1] : undefined;
  const path = rattlePath(ctx, before === undefined ? rattle : String(JSON.parse(before)));
  const override = `\nlocal_path_override(module_name = "rattle", path = ${JSON.stringify(path)})\n`;
  writeFileSync(moduleFile, GENERATED_HEADER + moduleBazel(m) + override);
  writeFileSync(buildFile, GENERATED_HEADER + buildBazel(m));
  return m;
}

// AnTT libraries. AnTT reads them from folders, so each project has those that it uses in one, `.maston`.

const FOLDER = ".maston";
export const PROJECT = "antt-project.json";

/** Rattle's folder has AnTT's beside it. */
export function anttFolder(rattle: string): string {
  const lib = join(rattle, "antt", "lib");
  if (!existsSync(lib)) throw new PackagesError(`${rattle} has no antt/lib, which leads to AnTT`);
  return dirname(realpathSync(lib));
}

/** Writes theories below `folder`, each at theories/SCOPE/CRATE, with AnTT at antt. Their project files name each other so. Returns what it fetched, which has to agree with `old`. */
export async function layOut(
  client: Client,
  theories: Map<string, string>,
  folder: string,
  antt: string,
  old: Map<string, Locked> = new Map(),
): Promise<Map<string, Locked>> {
  // Everything is fetched first, so that a failure leaves what is there.
  const fetched = await Promise.all(
    [...theories].map(async ([name, version]) => {
      const archive = await client.download(moduleName(name), version);
      const locked = { version, sha256: sha256(archive) };
      checkLocked(old, name, locked);
      return { name, locked, ...read(archive) };
    }),
  );
  const other = fetched.find((it) => it.manifest.kind !== "theory" || it.manifest.name !== it.name || it.manifest.version !== it.locked.version);
  if (other) throw new ArchiveError(`the archive of ${other.name} ${other.locked.version} isn't that AnTT library`);
  mkdirSync(folder, { recursive: true });
  const link = join(folder, "antt");
  const found = lstatSync(link, { throwIfNoEntry: false });
  if (found && !found.isSymbolicLink()) throw new PackagesError(`${link} isn't a link to AnTT; move it away`);
  if (found) rmSync(link);
  symlinkSync(antt, link);
  rmSync(join(folder, "theories"), { recursive: true, force: true });
  for (const { name, files } of fetched) {
    for (const [path, data] of files) {
      const to = join(folder, "theories", name, path);
      mkdirSync(dirname(to), { recursive: true });
      writeFileSync(to, data);
    }
  }
  return new Map(fetched.map((it) => [it.name, it.locked]));
}

const inProject = { antt: `${FOLDER}/antt`, theory: (name: string) => `${FOLDER}/theories/${name}` };

/** The [theories] of a maston.toml with no [package], for a project that uses packages and isn't one. */
export function theoriesOf(text: string): Map<string, string> {
  let data: unknown;
  try {
    data = Bun.TOML.parse(text);
  } catch (e) {
    throw new PackagesError(`maston.toml doesn't parse: ${e instanceof Error ? e.message : String(e)}`);
  }
  const theories = isObject(data) ? (data["theories"] ?? {}) : {};
  if (!isObject(data) || Object.keys(data).some((k) => k !== "theories") || !isObject(theories)) {
    throw new PackagesError("a maston.toml with no [package] can only have [theories]");
  }
  return new Map(Object.entries(theories).map(([k, v]) => [checkPackage(k), checkVersion(v)]));
}

export const isPackage = (text: string) => /^\s*\[\s*package\s*\]/m.test(text);

/** Fetches what an AnTT project's maston.toml lists, and mounts it in the project's own antt-project.json. */
async function syncTheory(ctx: Context, registry: string, dir: string, rattle?: string, isLocked = false): Promise<void> {
  const folder = resolve(ctx.cwd, dir);
  const text = readText(join(folder, "maston.toml"));
  const file = join(folder, PROJECT);
  const old = isFile(file) ? readText(file) : "";
  let project: Json = {};
  try {
    const data: unknown = old ? JSON.parse(old) : {};
    if (isObject(data)) project = data;
  } catch {
    throw new PackagesError(`${join(dir, PROJECT)} doesn't parse`);
  }
  const mounts = isObject(project["mounts"]) ? project["mounts"] : {};
  const ours = (place: unknown) => typeof place === "string" && place.startsWith(`${FOLDER}/`);

  let roots: Map<string, string>;
  let next: string;
  if (isPackage(text)) {
    const m = parse(text);
    roots = new Map(Object.entries(m.theories));
    next = anttProject(m, inProject);
    const places = Object.values(mounts);
    if (old && old !== next && !(project["name"] === libraryName(m.name) && places.length && places.every(ours))) {
      throw new PackagesError(`${join(dir, PROJECT)} wasn't written by maston, so it stays; move it away to let \`packages.ts sync\` write it`);
    }
  } else {
    if (!old) throw new PackagesError(`there is no ${join(dir, PROJECT)} to mount the theories in`);
    roots = theoriesOf(text);
    const kept = Object.entries(mounts).filter(([, place]) => !ours(place) || String(place).startsWith(`${inProject.antt}/`));
    const added = [...roots.keys()].sort().map((name): [string, string] => [libraryName(name), inProject.theory(name)]);
    const clash = added.find(([name]) => kept.some(([other]) => other === name));
    if (clash) throw new PackagesError(`${join(dir, PROJECT)} already mounts another ${clash[0]}`);
    next = projectText({ ...project, mounts: Object.fromEntries([...kept, ...added]) });
  }
  const client = new Client(registry);
  const lockFile = join(folder, LOCK);
  const oldLock = isFile(lockFile) ? readText(lockFile) : "";
  const locked = oldLock ? readLock(oldLock) : new Map();
  const wanted = await client.resolve(roots, (message) => warn(ctx, message));
  const isCurrent = locked.size === wanted.size && [...wanted].every(([name, version]) => locked.get(name)?.version === version);
  if (isLocked && !isCurrent) throw new PackagesError(`${join(dir, LOCK)} doesn't fit maston.toml; run \`packages.ts sync\` without --locked, and commit it`);
  const fetched = await layOut(client, wanted, join(folder, FOLDER), anttFolder(rattlePath(ctx, rattle)), locked);
  const lock = lockText(fetched);
  if (lock !== oldLock && !isLocked) writeFileSync(lockFile, lock);
  if (next !== old) writeFileSync(file, next);
}

/** Writes what maston.toml stands for, for whatever it is that stands in the folder. */
export async function syncAny(ctx: Context, registry: string, dir: string, rattle?: string, isLocked = false): Promise<string> {
  const file = resolve(ctx.cwd, dir, "maston.toml");
  if (!isFile(file)) throw new PackagesError(`there is no ${join(dir, "maston.toml")}`);
  const text = readText(file);
  if (isPackage(text) && parse(text).kind !== "theory") {
    if (isLocked) throw new PackagesError("--locked is for an AnTT project; for a crate, build with Bazel's --lockfile_mode=error");
    syncFolder(ctx, dir, rattle);
    return `wrote ${join(dir, "MODULE.bazel")} and ${join(dir, "BUILD.bazel")}`;
  }
  await syncTheory(ctx, registry, dir, rattle, isLocked);
  return `wrote ${join(dir, PROJECT)}, and what it mounts to ${join(dir, FOLDER)}/`;
}

export async function sync(ctx: Context, registry: string, dir = ".", rattle?: string, isLocked = false): Promise<void> {
  ctx.out(await syncAny(ctx, registry, dir, rattle, isLocked));
}

export type Table = "dependencies" | "test-dependencies" | "theories";

/** maston.toml with the dependency set in its table, and the rest of the file as it was. */
export function tomlWithDependency(text: string, name: string, version: string, title: Table): string {
  const all = lines(text);
  const key = new RegExp(String.raw`^(\s*(["'])${escape(name)}\2\s*=\s*)(["'])[^"']*\3(.*)$`);

  const table = (of: string): [number, number] | undefined => {
    const header = new RegExp(String.raw`^\s*\[\s*${of}\s*\]\s*(#.*)?$`);
    const at = all.findIndex((line) => header.test(line));
    if (at < 0) return undefined;
    const next = all.findIndex((line, j) => j > at && line.trimStart().startsWith("["));
    return [at + 1, next < 0 ? all.length : next];
  };
  const lineOf = (of: string): number => {
    const [start, end] = table(of) ?? [0, 0];
    return all.findIndex((line, i) => i >= start && i < end && key.test(line));
  };

  const moved = title !== "dependencies" ? -1 : lineOf("test-dependencies");
  if (moved >= 0) all.splice(moved, 1);
  const at = lineOf(title);
  const body = table(title);
  if (at >= 0) {
    all[at] = (all[at] ?? "").replace(key, (_, before, _q, _v, after) => `${before}"${version}"${after}`);
  } else if (body) {
    let filled = -1;
    for (let i = body[0]; i < body[1]; i++) {
      const line = (all[i] ?? "").trim();
      if (line && !line.startsWith("#")) filled = i;
    }
    all.splice(filled >= 0 ? filled + 1 : body[0], 0, `"${name}" = "${version}"`);
  } else {
    if (all.at(-1)?.trim()) all.push("");
    all.push(`[${title}]`, `"${name}" = "${version}"`);
  }
  return all.join("\n") + "\n";
}

/** MODULE.bazel with a bazel_dep on the module at this version. */
export function moduleWithDependency(text: string, module: string, version: string): string {
  const wanted = new RegExp(String.raw`\bname\s*=\s*"${escape(module)}"`);
  for (const found of text.matchAll(BAZEL_DEP)) {
    let call = found[0];
    if (!wanted.test(call)) continue;
    const versions = /(\bversion\s*=\s*)"[^"]*"/g;
    call = versions.test(call)
      ? call.replace(versions, (_, before) => `${before}"${version}"`)
      : `${call.slice(0, -1).trimEnd().replace(/,+$/, "")}, version = "${version}")`;
    return text.slice(0, found.index) + call + text.slice(found.index + found[0].length);
  }
  if (text && !text.endsWith("\n")) text += "\n";
  return `${text}bazel_dep(name = "${module}", version = "${version}")\n`;
}

/** The bazel_deps that can be maston packages, as name to version. */
export function moduleDependencies(text: string): Map<string, string> {
  const found = new Map<string, string>();
  for (const [call] of text.matchAll(BAZEL_DEP)) {
    const name = /\bname\s*=\s*"([^"]*)"/.exec(call)?.[1];
    const version = /\bversion\s*=\s*"([^"]*)"/.exec(call)?.[1];
    if (name === undefined || version === undefined) continue;
    const pkg = name.replace(".", "/");
    if (/^[a-z][a-z0-9]*\/[a-z][a-z0-9_]*$/.test(pkg)) found.set(pkg, version);
  }
  return found;
}

// Commands

/** Every crate that these need, themselves too. One that the registry doesn't know needs nothing. */
async function crates(client: Client, roots: Map<string, string>): Promise<string[]> {
  const known = new Map<string, string>();
  const names = new Set(roots.keys());
  for (const [name, version] of roots) {
    try {
      if ((await client.package(name)).versions.some((v) => v.version === version)) known.set(name, version);
    } catch (e) {
      if (!(e instanceof ClientError && e.status === 404)) throw e;
    }
  }
  for (const name of (await client.resolve(known)).keys()) {
    if (kindOf(await client.package(name)) === "library") names.add(name);
    else names.delete(name);
  }
  return [...names].sort();
}

const kindOf = (info: Json) => (typeof info["kind"] === "string" ? info["kind"] : "library");

/** Refuses a crate that would bring a second one of some name, which Rattle can't link. */
async function refuseClash(client: Client, existing: Map<string, string>, own: Manifest | undefined, name: string, version: string) {
  const others = new Map([...existing].filter(([n]) => n !== name));
  const linked = new Set([...(await crates(client, others)), ...(own ? [own.name] : [])]);
  const byCrate = new Map([...linked].sort().map((n) => [crateName(n), n]));
  for (const added of await crates(client, new Map([[name, version]]))) {
    const clash = byCrate.get(crateName(added)) ?? added;
    if (clash !== added) {
      throw new PackagesError(`${added} and ${clash} are both crates named \`${crateName(added)}\`, and Rattle allows one of each`);
    }
  }
}

export async function add(
  ctx: Context,
  registry: string,
  spec: string,
  options: { test?: boolean; rattle?: string } = {},
): Promise<void> {
  const [name, wanted] = splitSpec(spec);
  const client = new Client(registry);
  const data = await client.package(name);
  if (data["builtin"]) throw new PackagesError(`${name} comes with the toolchain, so there is nothing to add`);
  const version = wanted || defaultVersion(data, name);
  const entry = versionEntry(data, name, version);
  const kind = kindOf(data);
  if (kind === "rules") throw new PackagesError(`${name} comes with the packages that need it`);
  const isTheory = kind === "theory";
  if (isTheory && options.test) throw new PackagesError("--test is for a crate");
  if (entry["yanked"]) warn(ctx, `${name} ${version} is yanked: ${clean(entry["yanked"])}`);
  const report = (use: string[]) => [`added ${name} ${version}`, ...use].forEach(ctx.out);
  const asImport = `from ${libraryName(name)} use ...`;
  const label = `["@${moduleName(name)}//:${crateName(name)}"]`;

  const place = (file: string) => join(ctx.cwd, file);
  const [tomlFile, moduleFile] = [place("maston.toml"), place("MODULE.bazel")];
  const oldToml = isFile(tomlFile) ? readText(tomlFile) : "";
  const isAntt = isPackage(oldToml) ? parse(oldToml).kind === "theory" : isFile(place(PROJECT)) && !isFile(moduleFile);

  if (isAntt) {
    if (!isTheory) throw new PackagesError(`${name} is a Rattle crate, and an AnTT library can use only AnTT libraries`);
    const next = tomlWithDependency(oldToml, name, version, "theories");
    const listed = isPackage(next) ? parse(next).theories[name] : theoriesOf(next).get(name);
    if (listed !== version) throw new PackagesError(`can't edit maston.toml safely; add "${name}" = "${version}" by hand`);
    writeFileSync(tomlFile, next);
    try {
      await syncTheory(ctx, client.registry, ".", options.rattle);
    } catch (e) {
      if (oldToml) writeFileSync(tomlFile, oldToml);
      else rmSync(tomlFile);
      throw e;
    }
    report([asImport]);
    return;
  }

  if (isPackage(oldToml)) {
    const own = parse(oldToml);
    if (own.kind === "rules") throw new PackagesError("the rules depend on no package");
    let title: Table = "theories";
    if (!isTheory) {
      await refuseClash(client, new Map(Object.entries({ ...own.dependencies, ...own.testDependencies })), own, name, version);
      // A dependency that is already an ordinary one stays ordinary.
      title = options.test && !Object.hasOwn(own.dependencies, name) ? "test-dependencies" : "dependencies";
      if (options.test && title === "dependencies") warn(ctx, `${name} is already a dependency, so its version is set there`);
    }
    const newText = tomlWithDependency(oldToml, name, version, title);
    const updated = parse(newText);
    const now = { dependencies: updated.dependencies, "test-dependencies": updated.testDependencies, theories: updated.theories }[title];
    if (now[name] !== version) throw new PackagesError(`can't edit maston.toml safely; add "${name}" = "${version}" by hand`);
    if (entry["rattle"] && entry["rattle"] !== own.rattle) {
      const theirs = clean(entry["rattle"]).slice(0, 12);
      warn(ctx, `${name} ${version} was published for Rattle ${theirs}, not ${own.rattle.slice(0, 12)}`);
    }
    writeFileSync(tomlFile, newText);
    ensureBazelrc(ctx.cwd, client.registry);
    if (writtenByMaston(moduleFile)) syncFolder(ctx, ".");
    else ctx.out("run `packages.ts sync` to write the Bazel files");
    report([isTheory ? `theories = ${label}, and in specs/ and proofs/: ${asImport}` : `deps = ${label}`]);
    return;
  }

  if (!isFile(moduleFile)) throw new PackagesError(`there is no maston.toml, MODULE.bazel or ${PROJECT} here`);
  if (options.test) throw new PackagesError("--test needs a maston.toml; MODULE.bazel has one kind of dependency");
  const oldText = readText(moduleFile);
  if (!isTheory) await refuseClash(client, moduleDependencies(oldText), undefined, name, version);
  const rules = typeof entry["rules"] === "string" && entry["rules"] ? entry["rules"] : RULES_VERSION;
  const oldRules = moduleDependencies(oldText).get("maston/rules");
  const withRules =
    oldRules !== undefined && compareVersions(oldRules, rules) >= 0 ? oldText : moduleWithDependency(oldText, "maston.rules", rules);
  writeFileSync(moduleFile, moduleWithDependency(withRules, moduleName(name), version));
  ensureBazelrc(ctx.cwd, client.registry);
  if (!/^bazel_dep\s*\([^()]*"rattle"/m.test(oldText)) {
    warn(ctx, 'MODULE.bazel also needs bazel_dep(name = "rattle") and a local_path_override for it');
  }
  report([
    `load("@maston.rules//:defs.bzl", "rattle_binary")   # in place of @rattle//bazel:rules.bzl; it has rattle_library too`,
    isTheory ? `theories = ${label}, and in specs/ and proofs/: ${asImport}` : `deps = ${label}`,
  ]);
}

const NEW_LIB = `\
//! Each function has a contract that it returns what its namesake in \`specs/Lib.antt\` does.

#![targets("x86_64-linux")]
#![total]

/// An ASCII digit.
pub fn is_digit(b: u8) -> bool
    ensures { result ≡ specs.is_digit b }
{
    48 <= b && b <= 57
}
`;

const NEW_PROOFS = `\
-- What proves each goal that has no answer here. Without this line, every goal needs one.
pub from Rattle.core.specs.Lemmas.Auto use auto as default_tactic
`;

const NEW_SPEC = `\
-- What the functions of src/lib.rt return.
from Prim.Native.Nat use ℕ
from native.Bool use leb
from std.Bool use Bool, ◌&&◌

-- An ASCII digit: from \`0\` to \`9\`.
abbrev pub is_digit : ℕ → Bool
is_digit b = leb 48 b && leb b 57
`;

const NEW_THEORY = `\
from Prim.Native.Nat use ℕ, ◌+◌
from std.Path use ◌≡◌

-- Twice a number.
abbrev pub double : ℕ → ℕ
double n = n + n

-- Doubling a sum doubles both parts.
pub double_sum : (a b : ℕ) → double (a + b) ≡ double a + double b
double_sum a b = omega
`;

const newBazelrc = (registry: string) => `\
common --registry=${registry}/bazel
common --registry=${BCR}
build --incompatible_strict_action_env
build --sandbox_default_allow_network=false
build --keep_going
test --test_output=errors

# Your own options.
try-import %workspace%/user.bazelrc
`;

const NEW_GITIGNORE = "/bazel-*\n/MODULE.bazel\n/BUILD.bazel\n/user.bazelrc\n";

/** `new`: a folder, named for the package, that checks as it is. */
export async function newPackage(
  ctx: Context,
  registry: string,
  spec: string,
  options: { rattle?: string; theory?: boolean } = {},
): Promise<void> {
  const name = checkPackage(spec);
  const scope = scopeOf(name);
  const crate = crateName(name);
  const url = checkUrl(registry);
  const rattle = rattlePath(ctx, options.rattle);
  const m = manifest({
    name,
    version: "0.1.0",
    description: `The ${crate} ${options.theory ? "library" : "crate"} of ${scope}`,
    license: "MIT",
    rattle: rattleCommit(rattle),
    ...(options.theory ? { kind: "theory", antt: ["std", "native"] } : {}),
  });
  const folder = resolve(ctx.cwd, crate);
  if (existsSync(folder) && (!statSync(folder).isDirectory() || readdirSync(folder).length > 0)) {
    throw new PackagesError(`${crate} is there already`);
  }
  if (RESERVED_SCOPES.has(scope)) {
    warn(ctx, `the scope \`${scope}\` is reserved, so only an administrator can publish this`);
  }
  const files: Record<string, string> = {
    "maston.toml": toToml(m),
    "README.md": `# ${crate}: what it does\n`,
    ...(options.theory
      ? { "src/Lib.antt": NEW_THEORY, ".gitignore": `/${FOLDER}\n/${PROJECT}\n` }
      : {
          "src/lib.rt": NEW_LIB,
          "specs/Lib.antt": NEW_SPEC,
          "proofs/Lib.antt": NEW_PROOFS,
          ".bazelversion": "9.3.1\n",
          ".bazelrc": newBazelrc(url),
          ".gitignore": NEW_GITIGNORE,
        }),
  };
  for (const [path, text] of Object.entries(files)) {
    mkdirSync(dirname(join(folder, path)), { recursive: true });
    writeFileSync(join(folder, path), text);
  }
  await syncAny(ctx, url, crate, rattle);
  ctx.out(`made ${crate}/; ${options.theory ? "check" : "build"} it with \`cd ${crate} && ${options.theory ? "antt check src" : `bazel build :${crate}`}\``);
}
