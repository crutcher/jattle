/** The registry's HTTP API, and what its answers say. */
import { FolderRegistry } from "./folder.ts";
import { compareVersions, isCompatible } from "./manifest.ts";

const NAME = /^[a-z][a-z0-9]*\/[a-z][a-z0-9_]*$/;
// A registry indexes a large archive before it answers.
const TIMEOUT = 15 * 60_000;
const LOCAL_HOSTS = ["127.0.0.1", "localhost", "[::1]"];

/** An expected failure, shown as one line. */
export class PackagesError extends Error {}

/** A failed request; `status` is 0 if there was no HTTP answer. */
export class ClientError extends Error {
  readonly status: number;

  constructor(message: string, status = 0) {
    super(message);
    this.status = status;
  }
}

export type Json = Record<string, unknown>;
export type Version = Json & { version: string };
export type PackageInfo = Json & { versions: Version[] };

export function isObject(value: unknown): value is Json {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** A stranger's string, made safe to print on one line. */
export function clean(text: unknown): string {
  return String(text)
    .replace(/[\p{C}\p{Z}\s]+/gu, " ")
    .trim();
}

/** An http(s) or file URL that is safe to write into a .bazelrc, without its trailing slash. */
export function checkUrl(url: string): string {
  if (!/^(https?:\/\/|file:\/\/\/)[A-Za-z0-9._~:/[\]%-]+$/.test(url)) {
    throw new ClientError(`'${clean(url)}' isn't an http, https or file:/// registry URL`);
  }
  return url.replace(/\/+$/, "");
}

export function checkPackage(name: unknown): string {
  if (typeof name !== "string" || !NAME.test(name)) {
    throw new ClientError(`'${clean(name)}' isn't a package name like scope/crate`);
  }
  return name;
}

export function checkVersion(version: unknown): string {
  const refusal = () => new ClientError(`'${clean(version)}' isn't a version like 1.2.3`);
  if (typeof version !== "string") throw refusal();
  try {
    compareVersions(version, version);
  } catch {
    throw refusal();
  }
  return version;
}

/** `scope/crate@1.2.3` as its name and version; the version may be empty. */
export function splitSpec(spec: string): [string, string] {
  const at = spec.indexOf("@");
  const name = checkPackage(at < 0 ? spec : spec.slice(0, at));
  return [name, at < 0 ? "" : checkVersion(spec.slice(at + 1))];
}

/** Keeps a proxy away from a registry on this machine, so that it never sees the token. Bun reads NO_PROXY. */
function spareFromProxy(url: string): void {
  const host = new URL(url).hostname;
  if (!LOCAL_HOSTS.includes(host)) return;
  for (const key of ["NO_PROXY", "no_proxy"]) {
    const listed = process.env[key]?.split(",") ?? [];
    if (!listed.includes(host)) process.env[key] = [...listed, host].join(",");
  }
}

async function send(url: string, init: RequestInit): Promise<Response> {
  spareFromProxy(url);
  return fetch(url, { ...init, signal: AbortSignal.timeout(TIMEOUT) });
}

/** The `error` of a JSON answer, on one line. */
function errorOf(text: string, reason: string): string {
  try {
    const data: unknown = JSON.parse(text);
    if (isObject(data) && "error" in data) return clean(data["error"]);
  } catch {}
  return clean(reason);
}

export class Client {
  readonly registry: string;
  readonly #token: string | undefined;
  readonly #folder: FolderRegistry | undefined;

  constructor(registry: string, token?: string) {
    this.registry = checkUrl(registry);
    if (this.registry.startsWith("file:")) this.#folder = new FolderRegistry(this.registry);
    if (token !== undefined && !/^[!-~]+$/.test(token)) {
      throw new ClientError("the token has spaces or characters that a token can't have");
    }
    this.#token = token;
  }

  /** The registry as Bazel takes it. `copy` is a folder for one that it can't use as it is. */
  forBazel(copy: string): string {
    return this.#folder ? this.#folder.copyIndex(copy) : `${this.registry}/bazel`;
  }

  async #answer(path: string, init: RequestInit): Promise<{ response: Response; bytes: Uint8Array }> {
    if (this.#folder) {
      const bytes = this.#folder.get(path);
      if (!bytes) return { response: new Response(null, { status: 404, statusText: "Not Found" }), bytes: new Uint8Array() };
      return { response: new Response(), bytes };
    }
    try {
      // A redirect would send the token on to wherever it points.
      const response = await send(this.registry + path, { ...init, redirect: "manual" });
      return { response, bytes: await response.bytes() };
    } catch (e) {
      const reason = e instanceof Error ? e.message : String(e);
      throw new ClientError(`can't reach the registry at ${this.registry}: ${clean(reason)}`);
    }
  }

  async #request(path: string, body?: Uint8Array | string, contentType?: string): Promise<Json> {
    const headers = new Headers();
    if (contentType) headers.set("Content-Type", contentType);
    if (body !== undefined && this.#token) headers.set("Authorization", `Bearer ${this.#token}`);
    const init: RequestInit = body === undefined ? { headers } : { method: "POST", headers, body: typeof body === "string" ? body : new Uint8Array(body) };
    const { response, bytes } = await this.#answer(path, init);
    const text = new TextDecoder().decode(bytes);
    if (!response.ok) {
      const why = errorOf(text, response.statusText);
      throw new ClientError(`the registry answered ${response.status}: ${why}`, response.status);
    }
    let data: unknown;
    try {
      data = JSON.parse(text);
    } catch {}
    if (!isObject(data)) throw new ClientError(`the registry's answer to ${path} isn't a JSON object`);
    return data;
  }

  async packages(query = ""): Promise<Json[]> {
    const path = `/api/v1/packages?${new URLSearchParams({ q: query })}`;
    let answer: Json;
    try {
      answer = await this.#request(path);
    } catch (e) {
      // One that is only files has the whole list in one. For the folder, its host may answer with a page or a redirect.
      answer = await this.#request("/api/v1/packages.json").catch(() => {
        throw e;
      });
    }
    const items = answer["packages"];
    if (!Array.isArray(items) || !items.every(isObject)) {
      throw new ClientError(`the registry's answer to ${path} has no list of packages`);
    }
    return items;
  }

  async package(name: string): Promise<PackageInfo> {
    const data = await this.#request(`/api/v1/packages/${checkPackage(name)}`);
    const versions = data["versions"];
    const isVersion = (v: unknown): v is Version => isObject(v) && "version" in v;
    if (!Array.isArray(versions) || !versions.every(isVersion)) {
      throw new ClientError(`the registry's answer about ${name} has no list of versions`);
    }
    for (const v of versions) checkVersion(v.version);
    return { ...data, versions };
  }

  async publish(archive: Uint8Array): Promise<Json> {
    if (this.#folder) return this.#folder.publish(archive);
    return this.#request("/api/v1/publish", archive, "application/gzip");
  }

  async record(name: string, version: string, record: object): Promise<Json> {
    if (this.#folder) return this.#folder.record(checkPackage(name), checkVersion(version), { ...record });
    const path = `/api/v1/packages/${checkPackage(name)}/${checkVersion(version)}/record`;
    return this.#request(path, JSON.stringify(record), "application/json");
  }

  /** A version's archive, as Bazel would fetch it. */
  async download(module: string, version: string): Promise<Uint8Array> {
    const path = `/dl/${module}/${checkVersion(version)}.tar.gz`;
    if (this.#folder) {
      const found = this.#folder.get(path);
      if (!found) throw new ClientError(`the registry has no ${path}`, 404);
      return found;
    }
    const url = this.registry + path;
    let response: Response;
    let bytes: Uint8Array;
    try {
      response = await send(url, {});
      bytes = await response.bytes();
    } catch (e) {
      const reason = e instanceof Error ? e.message : String(e);
      throw new ClientError(`can't reach the registry at ${this.registry}: ${clean(reason)}`);
    }
    if (!response.ok) {
      throw new ClientError(`the registry answered ${response.status}: ${clean(response.statusText)}`, response.status);
    }
    return bytes;
  }

  /**
   * The version of each package that Bazel would pick for these: the greatest that any of them asks for. `warn` hears
   * of each one that isn't compatible, by its number, with what some package asked for. That is no refusal, since
   * Bazel would make none, and a proof that no longer holds fails by itself.
   */
  async resolve(roots: Map<string, string>, warn: (message: string) => void = () => {}): Promise<Map<string, string>> {
    const picked = new Map<string, string>();
    const seen = new Set<string>();
    const queue = [...roots];
    for (let next = queue.pop(); next; next = queue.pop()) {
      const [name, version] = next;
      if (seen.has(`${name}@${version}`)) continue;
      seen.add(`${name}@${version}`);
      const old = picked.get(name);
      if (old === undefined || compareVersions(old, version) < 0) picked.set(name, version);
      // Bazel counts what a version asks for even if a greater one of the package wins.
      queue.push(...dependenciesOf(versionEntry(await this.package(name), name, version)));
    }
    // What only a version that lost asked for isn't needed.
    const needed = new Map<string, string>();
    const visit = async (name: string, least: string, by: string): Promise<void> => {
      const chosen = picked.get(name) as string;
      if (!isCompatible(least, chosen)) {
        warn(`${by} asks for ${name} ${least}, and gets ${chosen}, which may not be compatible`);
      }
      if (needed.has(name)) return;
      const version = picked.get(name) as string;
      needed.set(name, version);
      for (const below of dependenciesOf(versionEntry(await this.package(name), name, version))) await visit(...below, name);
    };
    for (const root of roots) await visit(...root, "this project");
    return needed;
  }
}

/** All that a version needs, as name to least version. */
export function dependenciesOf(entry: Json): Map<string, string> {
  const found = new Map<string, string>();
  for (const key of ["dependencies", "test_dependencies", "theories"]) {
    let value: unknown = entry[key] || {};
    if (Array.isArray(value)) {
      value = Object.fromEntries(
        value.filter(isObject).map((d) => [d["name"] ?? d["needs"], d["version"] ?? d["least"]]),
      );
    }
    if (!isObject(value)) throw new ClientError(`the registry's ${key} aren't a table`);
    for (const [name, version] of Object.entries(value)) found.set(checkPackage(name), checkVersion(version));
  }
  return found;
}

export function versionEntry(info: PackageInfo, name: string, version: string): Version {
  const entry = info.versions.find((v) => v.version === version);
  if (!entry) throw new PackagesError(`there is no ${name} ${version}`);
  return entry;
}

/** The registry's latest, or the newest that isn't yanked. */
export function defaultVersion(info: PackageInfo, name: string): string {
  const usable = info.versions
    .filter((v) => !v["yanked"])
    .map((v) => v.version)
    .sort((a, b) => compareVersions(b, a));
  const latest = info["latest"];
  if (typeof latest === "string" && usable.includes(latest)) return latest;
  const newest = usable.find((v) => !v.includes("-")) ?? usable[0];
  if (newest === undefined) throw new PackagesError(`every version of ${name} is yanked`);
  return newest;
}
