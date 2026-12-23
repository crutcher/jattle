/**
 * The manifest, den.toml: reading it, checking it, and writing the Bazel files that it stands for.
 * A registry writes what `toToml`, `moduleBazel` and `buildBazel` give for itself, and refuses an archive whose
 * bytes differ, so a change to one of them is a change to the format (docs/PACKAGING.md).
 */

const NAME = /^[a-z][a-z0-9_]*\/[a-z][a-z0-9_]*$/;
const VERSION =
  /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$/;
const COMMIT = /^[0-9a-f]{40}$/;
const KEYWORD = /^[a-z0-9-]{1,24}$/;
const SAFE_STRING = /^[A-Za-z0-9_.:*-]+$/;

export const RESERVED_SCOPES: Set<string> = new Set([
  "rattle", "antt", "den", "std", "core", "bazel", "rules", "boost",
]);

/**
 * The attributes of rattle_library that a package may set, with what each has to be. The rest either name files or
 * labels, which den writes itself, or would weaken a build (`proved`).
 */
export const BUILD_KEYS: ReadonlyMap<string, "bool" | "int" | "list"> = new Map([
  ["const_eval", "bool"],
  ["needs_type_depth", "int"],
  ["large", "bool"],
  ["proof_megabytes", "int"],
  ["sliced", "bool"],
  ["threads", "int"],
  ["unproved", "list"],
  ["unproved_tests", "list"],
  ["axioms", "list"],
]);

export class ManifestError extends Error {
  override name = "ManifestError";
}

export interface Manifest {
  name: string;
  version: string;
  description: string;
  license: string;
  rattle: string;
  repository: string;
  keywords: string[];
  kind: string;
  std: boolean;
  dependencies: Record<string, string>;
  testDependencies: Record<string, string>;
  build: Record<string, boolean | number | string[]>;
}

/** Orders strings by code point, as Python's `sorted` does. */
export function byCodePoint(a: string, b: string): number {
  return Buffer.compare(Buffer.from(a), Buffer.from(b));
}

// What Python's `str.isspace` takes, which is not quite what `String.trim` takes.
const SPACE = String.raw`[\t-\r\x1c- \x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]`;
const EDGES = new RegExp(`^${SPACE}+|${SPACE}+$`, "g");

/** Python's `str.strip()`. */
export function strip(text: string): string {
  return text.replace(EDGES, "");
}

/** A string as Python's `repr` writes it, for messages. */
function quote(text: string): string {
  const q = text.includes("'") && !text.includes('"') ? '"' : "'";
  const body = text.replace(/[\\\x00-\x1f\x7f-\x9f]|['"]/g, (c) => {
    if (c === "\\") return "\\\\";
    if (c === "'" || c === '"') return c === q ? `\\${c}` : c;
    if (c === "\n") return "\\n";
    if (c === "\r") return "\\r";
    if (c === "\t") return "\\t";
    return `\\x${c.charCodeAt(0).toString(16).padStart(2, "0")}`;
  });
  return q + body + q;
}

/** `verne/nat` as a Bazel module: `verne.nat`. */
export function moduleName(pkg: string): string {
  return pkg.replaceAll("/", ".");
}

export function packageName(module: string): string {
  return module.replace(".", "/");
}

export function crateName(pkg: string): string {
  return pkg.split("/")[1] ?? "";
}

export function scopeOf(pkg: string): string {
  return pkg.split("/")[0] ?? "";
}

interface Version {
  release: bigint[];
  /** Empty for a release. */
  pre: string[];
}

function parseVersion(version: string): Version {
  const m = VERSION.exec(version);
  if (!m) throw new ManifestError(`${quote(version)} isn't a version like 1.2.3`);
  return { release: [BigInt(m[1]!), BigInt(m[2]!), BigInt(m[3]!)], pre: m[4] ? m[4].split(".") : [] };
}

const order = (a: bigint, b: bigint): number => (a < b ? -1 : a > b ? 1 : 0);

/** Orders versions as Bazel and SemVer do: a prerelease comes before its release. */
export function compareVersions(a: string, b: string): number {
  const x = parseVersion(a);
  const y = parseVersion(b);
  for (let i = 0; i < 3; i++) {
    const c = order(x.release[i]!, y.release[i]!);
    if (c !== 0) return c;
  }
  if (x.pre.length === 0 || y.pre.length === 0) {
    return Number(x.pre.length === 0) - Number(y.pre.length === 0);
  }
  for (let i = 0; i < Math.min(x.pre.length, y.pre.length); i++) {
    const p = x.pre[i]!;
    const q = y.pre[i]!;
    const pNumber = /^[0-9]+$/.test(p);
    const qNumber = /^[0-9]+$/.test(q);
    // A number comes before a word.
    if (pNumber !== qNumber) return pNumber ? -1 : 1;
    const c = pNumber ? order(BigInt(p), BigInt(q)) : byCodePoint(p, q);
    if (c !== 0) return c;
  }
  return Math.sign(x.pre.length - y.pre.length);
}

function need(ok: unknown, message: string): asserts ok {
  if (!ok) throw new ManifestError(message);
}

function check(m: Manifest): Manifest {
  need(NAME.test(m.name), `the name ${quote(m.name)} isn't SCOPE/CRATE in lowercase, digits and \`_\``);
  parseVersion(m.version);
  need(strip(m.description), "the package needs a description");
  need([...m.description].length <= 300, "the description is over 300 characters");
  need(strip(m.license), "the package needs a license");
  need(m.kind === "library", `den can't package a ${quote(m.kind)} yet, only a library`);
  need(COMMIT.test(m.rattle), "toolchain.rattle has to be a full commit of the Rattle repository");
  need(!m.repository || m.repository.startsWith("https://"), "the repository has to be an https URL");
  need(m.keywords.length <= 8, "at most 8 keywords");
  need(
    m.keywords.every((k) => typeof k === "string" && KEYWORD.test(k)),
    "a keyword has lowercase letters, digits and `-`",
  );
  const crates = new Map([[crateName(m.name), m.name]]);
  for (const [name, version] of [...Object.entries(m.dependencies), ...Object.entries(m.testDependencies)]) {
    need(NAME.test(name), `the dependency ${quote(name)} isn't SCOPE/CRATE`);
    need(typeof version === "string", `the version of ${name} has to be a string`);
    parseVersion(version);
    need(name !== m.name, `${name} can't depend on itself`);
    const other = crates.get(crateName(name)) ?? name;
    crates.set(crateName(name), other);
    need(
      other === name,
      `${other} and ${name} are both crates named \`${crateName(name)}\`, and Rattle allows one of each name in a program`,
    );
  }
  for (const [key, value] of Object.entries(m.build) as [string, unknown][]) {
    const kind = BUILD_KEYS.get(key);
    need(kind !== undefined, `[build] doesn't take \`${key}\``);
    const ok =
      kind === "bool" ? typeof value === "boolean" : kind === "int" ? Number.isSafeInteger(value) : Array.isArray(value);
    need(ok, `build.${key} has to be a ${kind}`);
    if (Array.isArray(value)) {
      need(
        value.every((v) => typeof v === "string" && SAFE_STRING.test(v)),
        `build.${key} has a bad name in it`,
      );
    }
  }
  return m;
}

/** A manifest from its fields, with the defaults filled in, checked. */
export function manifest(
  fields: Partial<Manifest> & Pick<Manifest, "name" | "version" | "description" | "license" | "rattle">,
): Manifest {
  return check({
    name: fields.name,
    version: fields.version,
    description: fields.description,
    license: fields.license,
    rattle: fields.rattle,
    repository: fields.repository ?? "",
    keywords: fields.keywords ?? [],
    kind: fields.kind ?? "library",
    std: fields.std ?? true,
    dependencies: fields.dependencies ?? {},
    testDependencies: fields.testDependencies ?? {},
    build: fields.build ?? {},
  });
}

type Table = Record<string, unknown>;

function isTable(value: unknown): value is Table {
  return typeof value === "object" && value !== null && Object.getPrototypeOf(value) === Object.prototype;
}

/**
 * `text` as Bun.TOML may read it and give what Python's tomllib (TOML 1.0) would. Bun reads `2.0` as the integer 2,
 * so every float becomes a date, which no key of ours takes; and it takes some of TOML 1.1, which is refused here.
 * Duplicate keys and tables Bun refuses itself.
 */
function asToml10(text: string): string {
  if (text.startsWith("\ufeff")) throw new ManifestError("den.toml doesn't parse: it starts with a byte order mark");
  // Strings and comments first, so that nothing inside one is taken for syntax.
  const token =
    /"""(?:\\[\s\S]|[^\\])*?"""(?!")|'''[\s\S]*?'''(?!')|"(?:\\.|[^"\\\n])*"|'[^'\n]*'|#[^\n]*|[[\]{},=\n]|[^"'#[\]{},=\n]+|[\s\S]/g;
  const open: string[] = [];
  let out = "";
  let last = "";
  for (const [t] of text.matchAll(token)) {
    let piece = t;
    const bare = t.trim();
    if (t.startsWith('"')) {
      for (const [escape] of t.matchAll(/\\[\s\S]/g)) {
        if (escape === "\\x" || escape === "\\e") {
          throw new ManifestError(`den.toml doesn't parse: \`${escape}\` is not an escape`);
        }
      }
    } else if (t === "[" || t === "{") open.push(t);
    else if (t === "]" || t === "}") {
      if (t === "}" && last === ",") throw new ManifestError("den.toml doesn't parse: a comma before `}`");
      open.pop();
    } else if (t === "\n" || t.startsWith("#")) {
      if (open.at(-1) === "{") throw new ManifestError("den.toml doesn't parse: an inline table is over one line");
    } else if (
      (last === "=" || last === "[" || last === ",") &&
      /^[+-]?(?:[0-9][0-9_]*(?:\.[0-9]|[eE])|inf\b|nan\b)/.test(bare)
    ) {
      piece = " 1979-01-01 ";
    }
    out += piece;
    if (bare && !t.startsWith("#")) last = bare;
  }
  return out;
}

const list = (keys: string[]): string => keys.sort(byCodePoint).join(", ");

export function parse(text: string): Manifest {
  let data: Table;
  try {
    data = Bun.TOML.parse(asToml10(text)) as Table;
  } catch (e) {
    if (e instanceof ManifestError) throw e;
    throw new ManifestError(`den.toml doesn't parse: ${e instanceof Error ? e.message : String(e)}`);
  }
  const known = ["package", "toolchain", "dependencies", "test-dependencies", "build"];
  const extraTables = Object.keys(data).filter((k) => !known.includes(k));
  if (extraTables.length) throw new ManifestError(`den.toml has an unknown table: ${list(extraTables)}`);
  if (!Object.values(data).every(isTable)) throw new ManifestError("den.toml has a value where a table belongs");
  const table = (name: string): Table => (Object.hasOwn(data, name) ? (data[name] as Table) : {});

  const toolchain = table("toolchain");
  const extraTool = Object.keys(toolchain).filter((k) => k !== "rattle");
  if (extraTool.length) throw new ManifestError(`[toolchain] has an unknown key: ${list(extraTool)}`);
  const pkg = table("package");
  const fields = ["name", "version", "description", "license", "repository", "keywords", "kind"];
  const extra = Object.keys(pkg).filter((k) => !fields.includes(k));
  if (extra.length) throw new ManifestError(`[package] has an unknown key: ${list(extra)}`);
  const missing = ["name", "version", "description", "license"].filter((k) => !Object.hasOwn(pkg, k));
  if (missing.length) throw new ManifestError(`[package] needs ${list(missing)}`);

  const build = table("build");
  const std = Object.hasOwn(build, "std") ? build["std"] : true;
  const keywords = Object.hasOwn(pkg, "keywords") ? pkg["keywords"] : [];
  const dependencies = table("dependencies");
  const testDependencies = table("test-dependencies");
  const strings = [
    ...Object.entries(pkg).filter(([k]) => k !== "keywords").map(([, v]) => v),
    ...Object.values(dependencies),
    ...Object.values(testDependencies),
    Object.hasOwn(toolchain, "rattle") ? toolchain["rattle"] : "",
  ];
  if (!strings.every((s) => typeof s === "string") || !Array.isArray(keywords) || typeof std !== "boolean") {
    throw new ManifestError("den.toml has a value of the wrong type");
  }
  return manifest({
    ...(pkg as Pick<Manifest, "name" | "version" | "description" | "license">),
    rattle: (toolchain["rattle"] ?? "") as string,
    std,
    dependencies: dependencies as Record<string, string>,
    testDependencies: testDependencies as Record<string, string>,
    build: Object.fromEntries(Object.entries(build).filter(([k]) => k !== "std")) as Manifest["build"],
  });
}

const sorted = <T>(record: Record<string, T>): [string, T][] =>
  Object.entries(record).sort(([a], [b]) => byCodePoint(a, b));

type TomlValue = boolean | number | string | TomlValue[];

function toml(value: TomlValue): string {
  if (typeof value === "boolean" || typeof value === "number") return String(value);
  if (Array.isArray(value)) return `[${value.map(toml).join(", ")}]`;
  const escaped = value
    .replaceAll("\\", "\\\\")
    .replaceAll('"', '\\"')
    .replaceAll("\n", "\\n")
    .replace(/[\x00-\x1f\x7f]/g, (c) => `\\u${c.charCodeAt(0).toString(16).padStart(4, "0")}`);
  return `"${escaped}"`;
}

/** The canonical den.toml, which is what an archive holds. */
export function toToml(m: Manifest): string {
  const lines = ["[package]"];
  for (const key of ["name", "version", "description", "license", "repository", "keywords"] as const) {
    if (m[key].length) lines.push(`${key} = ${toml(m[key])}`);
  }
  lines.push(`kind = ${toml(m.kind)}`, "", "[toolchain]", `rattle = ${toml(m.rattle)}`);
  for (const [title, deps] of [["dependencies", m.dependencies], ["test-dependencies", m.testDependencies]] as const) {
    const entries = sorted(deps);
    if (entries.length) lines.push("", `[${title}]`, ...entries.map(([n, v]) => `${toml(n)} = ${toml(v)}`));
  }
  const build: [string, TomlValue][] = sorted(m.build);
  if (!m.std) build.push(["std", false]);
  if (build.length) lines.push("", "[build]", ...build.map(([k, v]) => `${k} = ${toml(v)}`));
  return lines.join("\n") + "\n";
}

/** Test dependencies are ordinary ones here, since Rattle proves a crate's tests whenever it builds the crate. */
export function moduleBazel(m: Manifest): string {
  const lines = [`module(name = "${moduleName(m.name)}", version = "${m.version}")`, "", 'bazel_dep(name = "rattle")'];
  for (const [name, version] of sorted({ ...m.dependencies, ...m.testDependencies })) {
    lines.push(`bazel_dep(name = "${moduleName(name)}", version = "${version}")`);
  }
  return lines.join("\n") + "\n";
}

export function buildBazel(m: Manifest): string {
  const labels = (deps: Record<string, string>): string[] =>
    Object.keys(deps).sort(byCodePoint).map((n) => `@${moduleName(n)}//:${crateName(n)}`);
  const show = (value: boolean | number | string[]): string => {
    if (Array.isArray(value)) return `[${value.map((v) => `"${v}"`).join(", ")}]`;
    if (typeof value === "boolean") return value ? "True" : "False";
    return String(value);
  };
  const deps = [...labels(m.dependencies), ...(m.std ? ["@rattle//library/std"] : [])];
  const attributes: [string, string][] = [
    ["name", `"${crateName(m.name)}"`],
    ["visibility", '["//visibility:public"]'],
    ["deps", show(deps)],
  ];
  if (Object.keys(m.testDependencies).length) attributes.push(["test_deps", show(labels(m.testDependencies))]);
  for (const [k, v] of sorted(m.build)) attributes.push([k, show(v)]);
  const body = attributes.map(([k, v]) => `    ${k} = ${v},\n`).join("");
  return `load("@rattle//bazel:rules.bzl", "rattle_library")\n\nrattle_library(\n${body})\n`;
}
