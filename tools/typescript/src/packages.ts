#!/usr/bin/env bun
/**
 * Pack, publish, use, start and verify packages: Rattle crates, and AnTT libraries (docs/PACKAGING.md). The registry's server, its website and
 * its searches are in a repository of their own, maston.
 *
 *     bun tools/typescript/src/packages.ts pack [DIR] [-o FILE]                  a package's archive
 *     bun tools/typescript/src/packages.ts pack --workspace FILE --member CRATE
 *     bun tools/typescript/src/packages.ts publish [DIR] [--dry-run]
 *     bun tools/typescript/src/packages.ts publish --workspace FILE [--only CRATE,...]
 *     bun tools/typescript/src/packages.ts add SCOPE/CRATE[@VERSION] [--test]    from the folder that uses it: a
 *                                       Rattle package, a Bazel module that uses Rattle, or an AnTT project
 *     bun tools/typescript/src/packages.ts new SCOPE/CRATE [--theory]            a crate, or an AnTT library
 *     bun tools/typescript/src/packages.ts sync [DIR]                            what maston.toml stands for: a crate's
 *                                       Bazel files, or AnTT's project file and the libraries that it mounts
 *                                       (--locked fails if maston.lock would change)
 *     bun tools/typescript/src/packages.ts update [SCOPE/CRATE] [--breaking]     newer versions of what is used here
 *     bun tools/typescript/src/packages.ts registry DIR [--url URL]              makes a folder a registry, whose
 *                                       own URL is file://DIR; URL is where it is served, if it is
 *     bun tools/typescript/src/packages.ts verify SCOPE/CRATE[@VERSION] | --all
 *         [--rattle DIR] [--work DIR] [--jobs N] [--parallel N] [--cpus LIST] [--no-upload]
 *
 * `pack` and `publish` with no DIR, in a folder with a `maston-workspace.toml` and no `maston.toml`, take that workspace.
 * Every command takes `--registry URL` (default $MASTON_REGISTRY, or http://127.0.0.1:8737). The token is $MASTON_TOKEN
 * or ~/.config/maston/token. Rattle's folder is --rattle, $RATTLE, the `--override_module=rattle=` of ./user.bazelrc,
 * or ../rattle/rattle. `verify --parallel N` proves N packages at a time, each with --jobs, in WORK/w1 to WORK/wN.
 */
import { lstatSync, mkdirSync, symlinkSync, writeFileSync } from "node:fs";
import { join, normalize, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { gunzipSync } from "node:zlib";
import { ArchiveError, LIMITS, mostTar, pack, sha256 } from "../lib/packages/archive.ts";
import {
  add,
  type Context,
  expandUser,
  isFile,
  newPackage,
  rattlePath,
  readManifest,
  readText,
  sync,
} from "../lib/packages/consumer.ts";
import { FolderRegistry } from "../lib/packages/folder.ts";
import { crateName, ManifestError, moduleName, needs, type Manifest } from "../lib/packages/manifest.ts";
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
} from "../lib/packages/registry.ts";
import { update } from "../lib/packages/update.ts";
import { type Run, verify } from "../lib/packages/verify.ts";
import { Workspace } from "../lib/packages/workspace.ts";

const DEFAULT_REGISTRY = "http://127.0.0.1:8737";
const TOKEN_FILE = "~/.config/maston/token";
const WORKSPACE_FILE = "maston-workspace.toml";
// Python's tar has headers that this tool's doesn't.
const MOST_TAR_BYTES = 2 * mostTar(LIMITS);

export interface Environment extends Context {
  /** What runs Bazel for `verify`; a test gives its own. */
  run?: Run;
}

class UsageError extends Error {}

const OPTIONS = {
  pack: { workspace: { type: "string" }, member: { type: "string" }, output: { type: "string", short: "o" } },
  publish: { workspace: { type: "string" }, only: { type: "string" }, "dry-run": { type: "boolean" } },
  add: { test: { type: "boolean" }, rattle: { type: "string" } },
  new: { theory: { type: "boolean" }, rattle: { type: "string" } },
  sync: { rattle: { type: "string" }, locked: { type: "boolean" } },
  update: { breaking: { type: "boolean" }, rattle: { type: "string" } },
  registry: { url: { type: "string" } },
  verify: {
    all: { type: "boolean" },
    rattle: { type: "string" },
    work: { type: "string" },
    jobs: { type: "string" },
    parallel: { type: "string" },
    cpus: { type: "string" },
    "no-upload": { type: "boolean" },
  },
} as const;

type Command = keyof typeof OPTIONS;

interface Args {
  command: Command;
  registry: string;
  positional?: string;
  values: Record<string, string | boolean | undefined>;
}

const USAGE = `usage: packages.ts {${Object.keys(OPTIONS).join(",")}} ... [--registry URL]`;

function parseCommand(env: Environment, argv: string[]): Args {
  const [word, ...rest] = argv;
  if (word === undefined || !Object.hasOwn(OPTIONS, word)) throw new UsageError(USAGE);
  const command = word as Command;
  let parsed;
  try {
    parsed = parseArgs({
      args: rest,
      options: { ...OPTIONS[command], registry: { type: "string" } },
      allowPositionals: true,
      strict: true,
    });
  } catch (e) {
    throw new UsageError(e instanceof Error ? e.message : String(e));
  }
  const values = parsed.values as Args["values"];
  const [positional, extra] = parsed.positionals;
  if (extra !== undefined) throw new UsageError(`unrecognized arguments: ${parsed.positionals.slice(1).join(" ")}`);
  if (positional === undefined && ["add", "new", "registry"].includes(command)) {
    throw new UsageError(`${command} needs a ${command === "registry" ? "folder" : "package"}`);
  }
  const given = values["registry"];
  const registry = typeof given === "string" ? given : env.env["MASTON_REGISTRY"] || DEFAULT_REGISTRY;
  return { command, registry, positional, values };
}

const text = (args: Args, key: string) => {
  const value = args.values[key];
  return typeof value === "string" ? value : undefined;
};

function count(args: Args, key: string, otherwise: number): number {
  const value = text(args, key);
  if (value === undefined) return otherwise;
  if (!/^\s*[+-]?\d+\s*$/.test(value)) throw new UsageError(`--${key}: invalid int value: '${value}'`);
  if (Number(value) < 1) throw new PackagesError(`--${key} has to be at least 1`);
  return Number(value);
}

function readToken(env: Environment): string {
  const set = env.env["MASTON_TOKEN"]?.trim();
  if (set) return set;
  const file = expandUser(env, TOKEN_FILE);
  const token = isFile(file) ? readText(file).trim() : "";
  if (!token) {
    throw new PackagesError(`this needs a token: set MASTON_TOKEN, or put one in ${file} (\`maston token NAME\` makes one)`);
  }
  env.err(`packages: using the token in ${file}`);
  return token;
}

/** A registry that is a folder has no accounts. */
const tokenFor = (env: Environment, registry: string) => (registry.startsWith("file:") ? undefined : readToken(env));

/** The workspace file to use: the one given, or the current folder's when that isn't a package itself. */
function workspaceFile(env: Environment, args: Args): string | undefined {
  const given = text(args, "workspace");
  if (given !== undefined || args.positional !== undefined) return given;
  const here = (name: string) => isFile(join(env.cwd, name));
  return !here("maston.toml") && here(WORKSPACE_FILE) ? WORKSPACE_FILE : undefined;
}

interface Packed {
  manifest: Manifest;
  data: Uint8Array;
}

function packFolder(env: Environment, dir: string): Packed {
  const manifest = readManifest(env, dir);
  return { manifest, data: pack(resolve(env.cwd, dir), manifest) };
}

function memberManifest(ws: Workspace, crate: string): Manifest {
  if (!ws.members.has(crate)) throw new PackagesError(`${crate} isn't a member of the workspace`);
  return ws.manifest(crate);
}

function packMember(ws: Workspace, crate: string): Packed {
  const manifest = memberManifest(ws, crate);
  const folder = ws.members.get(crate) as string;
  return { manifest, data: pack(folder, manifest, { licenses: ws.licenses, root: ws.root }) };
}

function packCommand(env: Environment, args: Args): number {
  const file = workspaceFile(env, args);
  const member = text(args, "member");
  if (Boolean(file) !== Boolean(member)) throw new PackagesError("--workspace and --member go together");
  let packed: Packed;
  if (file && member) {
    if (args.positional !== undefined) throw new PackagesError("give a folder or a workspace's member, not both");
    packed = packMember(new Workspace(resolve(env.cwd, file)), member);
  } else {
    packed = packFolder(env, args.positional ?? ".");
  }
  const { manifest, data } = packed;
  const out = normalize(text(args, "output") || `${moduleName(manifest.name)}-${manifest.version}.tar.gz`);
  writeFileSync(resolve(env.cwd, out), data);
  env.out(`${out}  ${data.length} bytes  sha256 ${sha256(data)}`);
  return 0;
}

/** The named members and what they need, each after its dependencies. Other members aren't read. */
function chosenMembers(ws: Workspace, only: string): string[] {
  const order: string[] = [];
  const done = new Set<string>();
  const visit = (crate: string, above: string[]): void => {
    if (above.includes(crate)) throw new PackagesError(`these crates depend on each other: ${above.join(", ")}`);
    if (done.has(crate)) return;
    const m = memberManifest(ws, crate);
    for (const name of Object.keys(needs(m)).sort()) {
      visit(crateName(name), [...above, crate]);
    }
    done.add(crate);
    order.push(crate);
  };
  const scope = `${ws.settings["scope"]}/`;
  for (const part of only.split(",")) {
    const word = part.trim();
    const crate = word.startsWith(scope) ? word.slice(scope.length) : word;
    if (crate) visit(crate, []);
  }
  if (order.length === 0) throw new PackagesError("--only names no member");
  return order;
}

/**
 * Whether the published archive holds this one's tar. Bun and Python compress the same tar to different bytes, so
 * a version that maston's `publish` sent has another sha256 when it is packed here.
 */
async function sameContents(client: Client, name: string, version: string, old: string, data: Uint8Array): Promise<boolean> {
  const theirs = await client.download(moduleName(name), version);
  if (sha256(theirs) !== old) return false;
  try {
    return Buffer.from(gunzipSync(theirs, { maxOutputLength: MOST_TAR_BYTES })).equals(gunzipSync(data));
  } catch {
    return false;
  }
}

async function publishOne(env: Environment, client: Client, { manifest, data }: Packed): Promise<void> {
  const { name, version } = manifest;
  const digest = sha256(data);

  /** The registry's sha256 of this version, or "" if it has none. */
  const published = async (): Promise<string> => {
    try {
      const info = await client.package(name);
      const found = info.versions.find((v) => v.version === version);
      return found ? String(found["archive_sha256"]) : "";
    } catch (e) {
      if (e instanceof ClientError && e.status === 404) return "";
      throw e;
    }
  };

  const old = await published();
  if (!old) {
    try {
      await client.publish(data);
    } catch (e) {
      if (!(e instanceof ClientError)) throw e;
      // Someone, or an earlier try whose answer was lost, may have published it in between.
      if (e.status !== 409 || (await published()) !== digest) {
        throw new ClientError(`${name} ${version}: ${e.message}`, e.status);
      }
    }
    env.out(`published ${name} ${version}`);
  } else if (old === digest || (await sameContents(client, name, version, old, data))) {
    env.out(`already published ${name} ${version}`);
  } else {
    throw new PackagesError(`${name} ${version} is published with other contents, and a version never changes`);
  }
}

async function publishCommand(env: Environment, args: Args): Promise<number> {
  const file = workspaceFile(env, args);
  const only = text(args, "only");
  let packed: Packed[];
  if (file) {
    if (args.positional !== undefined) throw new PackagesError("give a folder or --workspace, not both");
    const ws = new Workspace(resolve(env.cwd, file));
    const crates = only !== undefined ? chosenMembers(ws, only) : ws.inOrder();
    // Everything is packed first, so that a bad member stops the run before anything is published.
    packed = crates.map((crate) => packMember(ws, crate));
  } else {
    if (only !== undefined) throw new PackagesError("--only needs --workspace");
    packed = [packFolder(env, args.positional ?? ".")];
  }
  if (args.values["dry-run"]) {
    for (const { manifest, data } of packed) {
      env.out(`would publish ${manifest.name} ${manifest.version}  ${data.length} bytes  sha256 ${sha256(data)}`);
    }
    return 0;
  }
  const client = new Client(args.registry, tokenFor(env, args.registry));
  for (const one of packed) await publishOne(env, client, one);
  return 0;
}

/** Every version with no record, each after the pending versions that it depends on. */
async function pendingVersions(client: Client): Promise<[string, string][]> {
  const pending = new Map<string, { target: [string, string]; needs: Map<string, string> }>();
  for (const found of await client.packages()) {
    // The rules prove nothing: they only call Rattle's.
    if (found["builtin"] || found["kind"] === "rules") continue;
    const name = checkPackage(found["name"]);
    for (const entry of (await client.package(name)).versions) {
      const verdict = "verdict" in entry ? entry["verdict"] : "pending";
      if (verdict === "pending" && !entry["yanked"]) {
        pending.set(`${name}@${entry.version}`, { target: [name, entry.version], needs: dependenciesOf(entry) });
      }
    }
  }
  const order: [string, string][] = [];
  const seen = new Set<string>();
  const visit = (key: string): void => {
    const found = pending.get(key);
    if (!found || seen.has(key)) return;
    seen.add(key);
    for (const need of [...found.needs].map(([n, v]) => `${n}@${v}`).sort()) visit(need);
    order.push(found.target);
  };
  for (const key of [...pending.keys()].sort()) visit(key);
  return order;
}

/** A worker's own folder, so that its Bazel server is its own; the disk cache is everyone's. */
function workerFolder(work: string, n: number): string {
  const folder = join(work, `w${n}`);
  const link = join(folder, "disk-cache");
  mkdirSync(folder, { recursive: true });
  const found = lstatSync(link, { throwIfNoEntry: false });
  if (!found) symlinkSync(join("..", "disk-cache"), link);
  else if (!found.isSymbolicLink()) throw new PackagesError(`${link} isn't a link to the shared disk cache`);
  return folder;
}

async function verifyCommand(env: Environment, args: Args): Promise<number> {
  const all = Boolean(args.values["all"]);
  if (Boolean(args.positional) === all) throw new PackagesError("give a package or --all");
  const jobs = count(args, "jobs", 6);
  const parallel = count(args, "parallel", 1);
  const upload = !args.values["no-upload"];
  const wanted = args.positional ? splitSpec(args.positional) : undefined;
  const client = new Client(args.registry, upload ? tokenFor(env, args.registry) : undefined);
  const rattle = rattlePath(env, text(args, "rattle"));
  const work = resolve(env.cwd, expandUser(env, text(args, "work") || "~/.cache/maston/verify"));

  let targets: [string, string][];
  if (wanted) {
    const [name, version] = wanted;
    targets = [[name, version || defaultVersion(await client.package(name), name)]];
  } else {
    targets = await pendingVersions(client);
    if (targets.length === 0) env.out("nothing is pending");
  }
  mkdirSync(join(work, "disk-cache"), { recursive: true });
  const workers = Math.min(parallel, targets.length);
  const folders = parallel === 1 ? [work] : Array.from({ length: workers }, (_, i) => workerFolder(work, i + 1));

  let status = 0;
  let stopped = false;
  const stop = () => {
    stopped = true;
  };
  const queue = [...targets];
  const worker = async (folder: string): Promise<void> => {
    for (let next = queue.shift(); next && !stopped; next = queue.shift()) {
      const [name, version] = next;
      env.err(`verifying ${name} ${version}`);
      let verdict: string | undefined;
      try {
        const options = { jobs, cpus: text(args, "cpus"), run: env.run, stopped: () => stopped };
        const record = await verify(client.registry, name, version, rattle, folder, options);
        if (upload) await client.record(name, version, record);
        else env.out(JSON.stringify(record, null, 2));
        verdict = record.verdict;
      } catch (e) {
        env.err(`packages: ${name} ${version}: ${clean(e instanceof Error ? e.message : e)}`);
        status = 1;
        continue;
      }
      env.err(`${name} ${version}: ${verdict}`);
      if (verdict === "failed") status = 1;
    }
  };
  process.on("SIGINT", stop).on("SIGTERM", stop);
  try {
    await Promise.all(folders.map(worker));
  } finally {
    process.off("SIGINT", stop).off("SIGTERM", stop);
  }
  if (stopped) throw new PackagesError("interrupted");
  return status;
}

async function dispatch(env: Environment, args: Args): Promise<number> {
  switch (args.command) {
    case "pack":
      return packCommand(env, args);
    case "publish":
      return publishCommand(env, args);
    case "add":
      await add(env, args.registry, args.positional ?? "", { test: Boolean(args.values["test"]), rattle: text(args, "rattle") });
      return 0;
    case "new":
      await newPackage(env, args.registry, args.positional ?? "", {
        theory: Boolean(args.values["theory"]),
        rattle: text(args, "rattle"),
      });
      return 0;
    case "sync":
      await sync(env, args.registry, args.positional, text(args, "rattle"), Boolean(args.values["locked"]));
      return 0;
    case "update":
      await update(env, args.registry, args.positional, { breaking: Boolean(args.values["breaking"]), rattle: text(args, "rattle") });
      return 0;
    case "registry": {
      const url = pathToFileURL(resolve(env.cwd, args.positional ?? "")).href;
      new FolderRegistry(checkUrl(url)).init(text(args, "url"));
      env.out(`the registry is ${url}`);
      return 0;
    }
    case "verify":
      return verifyCommand(env, args);
  }
}

/** True for a failure that the user can be told about in one line; anything else is a bug. */
function expected(e: unknown): e is Error {
  const kinds = [PackagesError, ClientError, ManifestError, ArchiveError];
  if (kinds.some((kind) => e instanceof kind)) return true;
  // A file system error, or a file that isn't UTF-8.
  return e instanceof Error && "code" in e && typeof e.code === "string";
}

const here = (): Environment => ({
  cwd: process.cwd(),
  env: process.env,
  out: (line) => console.log(line),
  err: (line) => console.error(line),
});

export async function main(argv: string[], env: Environment = here()): Promise<number> {
  if (argv.includes("-h") || argv.includes("--help")) {
    env.out(USAGE);
    return 0;
  }
  try {
    return await dispatch(env, parseCommand(env, argv));
  } catch (e) {
    if (e instanceof UsageError) {
      env.err(`packages: ${clean(e.message)}`);
      return 2;
    }
    if (!expected(e)) throw e;
    env.err(`packages: ${clean(e.message)}`);
    return 1;
  }
}

if (import.meta.main) process.exit(await main(process.argv.slice(2)));
