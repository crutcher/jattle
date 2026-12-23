/** `add`, `sync` and `new`: the commands of a folder that uses or starts a package. */
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import {
  buildBazel,
  crateName,
  manifest,
  type Manifest,
  moduleBazel,
  moduleName,
  parse,
  RESERVED_SCOPES,
  scopeOf,
  toToml,
} from "./manifest.ts";
import {
  checkPackage,
  checkUrl,
  clean,
  Client,
  ClientError,
  defaultVersion,
  dependenciesOf,
  PackagesError,
  splitSpec,
  versionEntry,
} from "./registry.ts";

const BCR = "https://bcr.bazel.build";
export const GENERATED_HEADER = "# Written by `den sync` from den.toml. Don't edit.\n";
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

/** Adds the registry lines that are missing, den's before any other. */
export function bazelrcWithRegistry(text: string, registry: string): string {
  const all = lines(text);
  const den = `--registry=${registry}/bazel`;
  const comment = (line: string) => line.trimStart().startsWith("#");
  const uses = (line: string) => line.includes("--registry=") && !comment(line);
  const first = all.findIndex(uses);
  if (!all.some((line) => uses(line) && line.split(/\s+/).includes(den))) {
    all.splice(first >= 0 ? first : all.length, 0, `common ${den}`);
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
  const file = join(folder, "den.toml");
  if (!isFile(resolve(ctx.cwd, file))) throw new PackagesError(`there is no ${file}`);
  return parse(readText(resolve(ctx.cwd, file)));
}

/** Writes MODULE.bazel and BUILD.bazel from den.toml, unless someone else wrote those that are there. */
export function syncFolder(ctx: Context, folder: string, rattle?: string): Manifest {
  const m = readManifest(ctx, folder);
  const [moduleFile, buildFile] = ["MODULE.bazel", "BUILD.bazel"].map((name) => resolve(ctx.cwd, folder, name)) as [string, string];
  for (const file of [moduleFile, buildFile]) {
    if (existsSync(file) && !(isFile(file) && readText(file).startsWith(GENERATED_HEADER))) {
      throw new PackagesError(`${file} wasn't written by den, so it stays; move it away to let \`packages.ts sync\` write it`);
    }
  }
  const before = !rattle && isFile(moduleFile) ? OVERRIDE.exec(readText(moduleFile))?.[1] : undefined;
  const path = rattlePath(ctx, before === undefined ? rattle : String(JSON.parse(before)));
  const override = `\nlocal_path_override(module_name = "rattle", path = ${JSON.stringify(path)})\n`;
  writeFileSync(moduleFile, GENERATED_HEADER + moduleBazel(m) + override);
  writeFileSync(buildFile, GENERATED_HEADER + buildBazel(m));
  return m;
}

export function sync(ctx: Context, dir = ".", rattle?: string): void {
  syncFolder(ctx, dir, rattle);
  ctx.out(`wrote ${join(dir, "MODULE.bazel")} and ${join(dir, "BUILD.bazel")}`);
}

/** den.toml with the dependency set in its table, and the rest of the file as it was. */
export function tomlWithDependency(text: string, name: string, version: string, test: boolean): string {
  const title = test ? "test-dependencies" : "dependencies";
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

  const moved = test ? -1 : lineOf("test-dependencies");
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

/** The bazel_deps that can be den packages, as name to version. */
export function moduleDependencies(text: string): Map<string, string> {
  const found = new Map<string, string>();
  for (const [call] of text.matchAll(BAZEL_DEP)) {
    const name = /\bname\s*=\s*"([^"]*)"/.exec(call)?.[1];
    const version = /\bversion\s*=\s*"([^"]*)"/.exec(call)?.[1];
    if (name === undefined || version === undefined) continue;
    const pkg = name.replace(".", "/");
    if (/^[a-z][a-z0-9_]*\/[a-z][a-z0-9_]*$/.test(pkg)) found.set(pkg, version);
  }
  return found;
}

// Commands

/** The roots and all that they depend on. A root that the registry doesn't know has no dependencies. */
async function closure(client: Client, roots: Map<string, string>): Promise<Set<string>> {
  const seen = new Set<string>();
  const names = new Set<string>();
  const queue = [...roots];
  for (let next = queue.pop(); next; next = queue.pop()) {
    const [name, version] = next;
    if (seen.has(`${name}@${version}`)) continue;
    seen.add(`${name}@${version}`);
    names.add(name);
    let info;
    try {
      info = await client.package(name);
    } catch (e) {
      if (e instanceof ClientError && e.status === 404) continue;
      throw e;
    }
    for (const entry of info.versions) {
      if (entry.version === version) queue.push(...dependenciesOf(entry));
    }
  }
  return names;
}

export async function add(ctx: Context, registry: string, spec: string, options: { test?: boolean } = {}): Promise<void> {
  const [name, wanted] = splitSpec(spec);
  const client = new Client(registry);
  const data = await client.package(name);
  if (data["builtin"]) throw new PackagesError(`${name} comes with the toolchain, so there is nothing to add`);
  const version = wanted || defaultVersion(data, name);
  const entry = versionEntry(data, name, version);
  const tomlFile = join(ctx.cwd, "den.toml");
  const moduleFile = join(ctx.cwd, "MODULE.bazel");
  let oldText: string;
  let existing: Map<string, string>;
  let own: Manifest | undefined;
  if (isFile(tomlFile)) {
    oldText = readText(tomlFile);
    own = parse(oldText);
    existing = new Map(Object.entries({ ...own.dependencies, ...own.testDependencies }));
  } else if (isFile(moduleFile)) {
    if (options.test) throw new PackagesError("--test needs a den.toml; MODULE.bazel has one kind of dependency");
    oldText = readText(moduleFile);
    existing = moduleDependencies(oldText);
  } else {
    throw new PackagesError("there is no den.toml or MODULE.bazel here");
  }

  const others = new Map([...existing].filter(([n]) => n !== name));
  const linked = await closure(client, others);
  if (own) linked.add(own.name);
  const crates = new Map([...linked].sort().map((n) => [crateName(n), n]));
  for (const added of [...(await closure(client, new Map([[name, version]])))].sort()) {
    const crate = crateName(added);
    const clash = crates.get(crate) ?? added;
    crates.set(crate, clash);
    if (clash !== added) {
      throw new PackagesError(`${added} and ${clash} are both crates named \`${crate}\`, and Rattle allows one of each`);
    }
  }

  if (entry["yanked"]) warn(ctx, `${name} ${version} is yanked: ${clean(entry["yanked"])}`);
  if (own) {
    // A dependency that is already an ordinary one stays ordinary.
    const test = Boolean(options.test) && !Object.hasOwn(own.dependencies, name);
    if (options.test && !test) warn(ctx, `${name} is already a dependency, so its version is set there`);
    const newText = tomlWithDependency(oldText, name, version, test);
    const updated = parse(newText);
    if ((test ? updated.testDependencies : updated.dependencies)[name] !== version) {
      throw new PackagesError(`can't edit den.toml safely; add "${name}" = "${version}" by hand`);
    }
    if (entry["rattle"] && entry["rattle"] !== own.rattle) {
      const theirs = clean(entry["rattle"]).slice(0, 12);
      warn(ctx, `${name} ${version} was published for Rattle ${theirs}, not ${own.rattle.slice(0, 12)}`);
    }
    writeFileSync(tomlFile, newText);
    ensureBazelrc(ctx.cwd, client.registry);
    if (isFile(moduleFile) && readText(moduleFile).startsWith(GENERATED_HEADER)) syncFolder(ctx, ".");
    else ctx.out("run `packages.ts sync` to write the Bazel files");
  } else {
    writeFileSync(moduleFile, moduleWithDependency(oldText, moduleName(name), version));
    ensureBazelrc(ctx.cwd, client.registry);
    if (!/^bazel_dep\s*\([^()]*"rattle"/m.test(oldText)) {
      warn(ctx, 'MODULE.bazel also needs bazel_dep(name = "rattle") and a local_path_override for it');
    }
  }
  ctx.out(`added ${name} ${version}`);
  ctx.out(`deps = ["@${moduleName(name)}//:${crateName(name)}"]`);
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

const NEW_GITIGNORE = "/bazel-*\n/MODULE.bazel\n/MODULE.bazel.lock\n/BUILD.bazel\n/user.bazelrc\n";

/** `new`: a folder, named for the crate, that builds and proves as it is. */
export function newPackage(ctx: Context, registry: string, spec: string, rattleGiven?: string): void {
  const name = checkPackage(spec);
  const scope = scopeOf(name);
  const crate = crateName(name);
  const url = checkUrl(registry);
  const rattle = rattlePath(ctx, rattleGiven);
  const m = manifest({
    name,
    version: "0.1.0",
    description: `The ${crate} crate of ${scope}`,
    license: "MIT",
    rattle: rattleCommit(rattle),
  });
  const folder = resolve(ctx.cwd, crate);
  if (existsSync(folder) && (!statSync(folder).isDirectory() || readdirSync(folder).length > 0)) {
    throw new PackagesError(`${crate} is there already`);
  }
  if (RESERVED_SCOPES.has(scope)) {
    warn(ctx, `the scope \`${scope}\` is reserved, so only an administrator can publish this`);
  }
  const files: Record<string, string> = {
    "den.toml": toToml(m),
    "README.md": `# ${crate}: what it does\n`,
    "src/lib.rt": NEW_LIB,
    "specs/Lib.antt": NEW_SPEC,
    "proofs/Lib.antt": NEW_PROOFS,
    ".bazelversion": "9.3.1\n",
    ".bazelrc": newBazelrc(url),
    ".gitignore": NEW_GITIGNORE,
  };
  for (const [path, text] of Object.entries(files)) {
    mkdirSync(dirname(join(folder, path)), { recursive: true });
    writeFileSync(join(folder, path), text);
  }
  syncFolder(ctx, crate, rattle);
  ctx.out(`made ${crate}/; build it with \`cd ${crate} && bazel build :${crate}\``);
}
