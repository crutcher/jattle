/**
 * A registry that is only a folder, such as a git repository: no server, no database. Its files stand at the paths
 * that the server answers at, so any place that serves files serves the same registry, and Bazel reads it as it is.
 *
 *     registry.json                             {"url": "https://…"}: where the folder is served, if it is
 *     api/v1/packages.json                      the packages
 *     api/v1/packages/SCOPE/CRATE               one package, with its versions and their records
 *     bazel/bazel_registry.json                 Bazel's own format from here on
 *     bazel/modules/SCOPE.CRATE/metadata.json
 *     bazel/modules/SCOPE.CRATE/VERSION/{MODULE.bazel,source.json}
 *     dl/SCOPE.CRATE/VERSION.tar.gz
 *
 * Whoever can write to the folder can publish to any scope. In a git repository, its review decides that.
 */
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { integrity, read, sha256 } from "./archive.ts";
import { byCodePoint, compareVersions, moduleName, needs, RULES } from "./manifest.ts";
import { checkUrl, ClientError, isObject, type Json, type PackageInfo, type Version } from "./registry.ts";

const API = "api/v1/packages";

export class FolderRegistry {
  readonly folder: string;

  /** `url` is the folder's own, `file:///…`. */
  constructor(url: string) {
    this.folder = fileURLToPath(url);
  }

  get(path: string): Uint8Array | undefined {
    const file = join(this.folder, path);
    return existsSync(file) && statSync(file).isFile() ? new Uint8Array(readFileSync(file)) : undefined;
  }

  /** Written beside its place and then moved there, so that nobody reads half of it. */
  #put(path: string, data: string | Uint8Array): void {
    const file = join(this.folder, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(`${file}.new`, data);
    renameSync(`${file}.new`, file);
  }

  #json(path: string): Json | undefined {
    const data = this.get(path);
    if (!data) return undefined;
    let value: unknown;
    try {
      value = JSON.parse(new TextDecoder().decode(data));
    } catch {}
    if (!isObject(value)) throw new ClientError(`${join(this.folder, path)} isn't a JSON object`);
    return value;
  }

  #putJson(path: string, value: Json): void {
    this.#put(path, JSON.stringify(value, null, 2) + "\n");
  }

  #package(name: string): PackageInfo | undefined {
    return this.#json(`${API}/${name}`) as PackageInfo | undefined;
  }

  #need(): void {
    if (!this.get("registry.json")) {
      throw new ClientError(`${this.folder} isn't a registry; \`packages.ts registry ${this.folder}\` makes it one`);
    }
  }

  /** Makes the folder a registry, or changes the URL that it is served at. With none, it is read where it stands. */
  init(url?: string): void {
    const old = this.#json("registry.json");
    if (!old && existsSync(this.folder) && readdirSync(this.folder).some((it) => !it.startsWith(".") && !/^(README|LICENSE)/.test(it))) {
      throw new ClientError(`${this.folder} has other files, so it stays as it is`);
    }
    this.#putJson("registry.json", url ? { url: checkUrl(url) } : {});
    this.#putJson("bazel/bazel_registry.json", {});
    if (!old) this.#putJson("api/v1/packages.json", { packages: [] });
    for (const { name } of this.#list()) for (const { version } of this.#package(name)?.versions ?? []) this.#putSource(name, version);
  }

  #list(): (Json & { name: string })[] {
    const all = this.#json("api/v1/packages.json")?.["packages"];
    return Array.isArray(all) ? all : [];
  }

  /**
   * Bazel's part of the registry, copied to a folder of its own, with archives from this one whatever its `url`. So a
   * version can be proved before anything serves it, as in a pull request. Returns the copy's URL.
   */
  copyIndex(to: string): string {
    rmSync(to, { recursive: true, force: true });
    cpSync(join(this.folder, "bazel"), to, { recursive: true });
    for (const { name } of this.#list()) {
      for (const { version } of this.#package(name)?.versions ?? []) {
        const [module, file] = [moduleName(name), join(to, "modules", moduleName(name), version, "source.json")];
        const source = JSON.parse(readFileSync(file, "utf8")) as Json;
        writeFileSync(file, JSON.stringify({ ...source, url: `${this.#here()}/dl/${module}/${version}.tar.gz` }));
      }
    }
    return pathToFileURL(to).href;
  }

  #here(): string {
    return pathToFileURL(this.folder).href.replace(/\/+$/, "");
  }

  /** Where Bazel gets an archive. It needs a whole URL, so a folder that has none is only for this machine. */
  #putSource(name: string, version: string): void {
    const [module, set] = [moduleName(name), this.#json("registry.json")?.["url"]];
    const base = typeof set === "string" ? set : this.#here();
    const [archive, place] = [this.get(`dl/${module}/${version}.tar.gz`), `bazel/modules/${module}/${version}`];
    if (!archive) throw new ClientError(`${this.folder} has no archive of ${name} ${version}`);
    this.#putJson(`${place}/source.json`, { url: `${base}/dl/${module}/${version}.tar.gz`, integrity: integrity(archive) });
  }

  #putPackage(name: string, kind: string, description: string, versions: Version[]): void {
    const order = [...versions].sort((a, b) => compareVersions(b.version, a.version));
    const rank = (v: Version): number => (v["verdict"] !== "failed" && !v["yanked"] ? 2 : 0) + (v.version.includes("-") ? 0 : 1);
    const latest = order.reduce((best, v) => (rank(v) > rank(best) ? v : best));
    this.#putJson(`${API}/${name}`, { name, kind, description, latest: latest.version, builtin: false, versions: order });
    const yanked = Object.fromEntries(order.filter((v) => v["yanked"]).map((v) => [v.version, v["yanked"]]));
    this.#putJson(`bazel/modules/${moduleName(name)}/metadata.json`, {
      versions: order.map((v) => v.version).reverse(),
      yanked_versions: yanked,
    });
    const entry = { name, kind, version: latest.version, description, verdict: latest["verdict"] };
    const packages = [...this.#list().filter((it) => it.name !== name), entry].sort((a, b) => byCodePoint(a.name, b.name));
    this.#putJson("api/v1/packages.json", { packages });
  }

  /** Adds a version, with the checks that a server makes. */
  publish(archive: Uint8Array): Json {
    this.#need();
    const { manifest } = read(archive);
    const { name, version, kind } = manifest;
    const old = this.#package(name);
    const found = old?.versions.find((v) => v.version === version);
    if (found && found["archive_sha256"] === sha256(archive)) return { new: false };
    if (found) throw new ClientError(`${name} ${version} is published already, and a version never changes`, 409);
    if (old && old["kind"] !== kind) throw new ClientError(`${name} is of kind ${String(old["kind"])}, and a package can't change its kind`, 409);

    const wanted: [string, string, string][] = [
      ...Object.entries(needs(manifest)).map(([n, v]): [string, string, string] => [n, v, Object.hasOwn(manifest.theories, n) ? "theory" : "library"]),
      ...(manifest.rules ? [[RULES, manifest.rules, "rules"] as [string, string, string]] : []),
    ];
    for (const [need, least, of] of wanted) {
      const info = this.#package(need);
      if (!info?.versions.some((v) => v.version === least)) throw new ClientError(`it depends on ${need} ${least}, which isn't in this registry`, 422);
      if (info["kind"] !== of) throw new ClientError(`${need} is of kind ${String(info["kind"])}, not ${of}`, 422);
    }

    const module = moduleName(name);
    this.#put(`dl/${module}/${version}.tar.gz`, archive);
    this.#put(`bazel/modules/${module}/${version}/MODULE.bazel`, new TextDecoder().decode(read(archive).files.get("MODULE.bazel")));
    this.#putSource(name, version);
    const entry: Version = {
      version,
      kind,
      archive_sha256: sha256(archive),
      verdict: "pending",
      yanked: "",
      published: Math.floor(Date.now() / 1000),
      rattle: manifest.rattle,
      rules: manifest.rules,
      dependencies: manifest.dependencies,
      test_dependencies: manifest.testDependencies,
      theories: manifest.theories,
    };
    this.#putPackage(name, kind, manifest.description, [...(old?.versions ?? []), entry]);
    return { new: true };
  }

  /** Keeps what `verify` found. */
  record(name: string, version: string, record: Json): Json {
    this.#need();
    const info = this.#package(name);
    const entry = info?.versions.find((v) => v.version === version);
    if (!info || !entry) throw new ClientError(`there is no ${name} ${version}`, 404);
    if (record["archive_sha256"] !== entry["archive_sha256"]) throw new ClientError("the record is of another archive", 409);
    Object.assign(entry, { verdict: record["verdict"], record });
    this.#putPackage(name, String(info["kind"]), String(info["description"]), info.versions);
    return { ok: true };
  }
}
