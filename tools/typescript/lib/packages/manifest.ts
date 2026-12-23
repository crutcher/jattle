/**
 * The manifest, maston.toml: reading it, checking it, and writing the Bazel files that it stands for.
 * A registry writes what `toToml`, `moduleBazel` and `buildBazel` give for itself, and refuses an archive whose
 * bytes differ, so a change to one of them is a change to the format (docs/PACKAGING.md).
 */

// A scope has no `_`, so that `acme_six`, which is what AnTT texts call `acme/six`, splits one way only.
const NAME = /^[a-z][a-z0-9]*\/[a-z][a-z0-9_]*$/;
const VERSION =
  /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$/;
const COMMIT = /^[0-9a-f]{40}$/;
const KEYWORD = /^[a-z0-9-]{1,24}$/;
const SAFE_STRING = /^[A-Za-z0-9_.:*-]+$/;

export const RESERVED_SCOPES: Set<string> = new Set([
  "rattle", "antt", "maston", "std", "core", "bazel", "rules", "boost",
  "native", "text", "collections", "seplogic", "reals", "prim",
]);

/** The version of `maston/rules`, the Bazel rules in ./rules, that a new package is for. */
export const RULES_VERSION = "0.1.0";
export const RULES = "maston/rules";

/** The libraries that come with AnTT, in this order, each with its folder in AnTT's. */
export const ANTT_LIBRARIES: ReadonlyMap<string, string> = new Map([
  ["std", "lib"],
  ["native", "lib/native"],
  ["text", "lib/native-text"],
  ["collections", "port/collections"],
  ["seplogic", "port/seplogic"],
  ["reals", "lib/reals"],
  ["reals_classical", "lib/reals-classical"],
]);

/** Those that Rattle's `antt_library` doesn't mount by itself. */
const EXTRA_LIBRARIES = ["reals", "reals_classical"];

/**
 * The attributes of rattle_library that a package may set, with what each has to be. The rest either name files or
 * labels, which maston writes itself, or would weaken a build (`proved`).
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
  /** `library` is a Rattle crate, `theory` an AnTT library, and `rules` the one package of Bazel rules. */
  kind: string;
  /** The version of `maston/rules` that builds it. */
  rules: string;
  /** A theory's libraries of ANTT_LIBRARIES. */
  antt: string[];
  std: boolean;
  dependencies: Record<string, string>;
  testDependencies: Record<string, string>;
  /** The AnTT libraries that it uses. */
  theories: Record<string, string>;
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

/** What AnTT texts call a theory. AnTT's own libraries keep their names. */
export function libraryName(pkg: string): string {
  return scopeOf(pkg) === "antt" ? crateName(pkg) : pkg.replace("/", "_");
}

/** All that a package needs, of each kind. */
export function needs(m: Manifest): Record<string, string> {
  return { ...m.dependencies, ...m.testDependencies, ...m.theories };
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

/**
 * Whether what works with `least` should work with `version`, as Julia reads version numbers: the first number that
 * isn't zero stays, so 0.1.2 can stand in for 0.1.0, and 0.2.0 can't.
 */
export function isCompatible(least: string, version: string): boolean {
  if (compareVersions(version, least) < 0) return false;
  const [a, b] = [least, version].map((it) => (it.split("-")[0] as string).split(".")) as [string[], string[]];
  const first = a.findIndex((it) => it !== "0");
  return a.slice(0, first < 0 ? 3 : first + 1).every((it, i) => it === b[i]);
}

function need(ok: unknown, message: string): asserts ok {
  if (!ok) throw new ManifestError(message);
}

function check(m: Manifest): Manifest {
  need(
    NAME.test(m.name),
    `the name ${quote(m.name)} isn't SCOPE/CRATE in lowercase and digits, with \`_\` allowed only in the second part`,
  );
  parseVersion(m.version);
  need(strip(m.description), "the package needs a description");
  need([...m.description].length <= 300, "the description is over 300 characters");
  need(strip(m.license), "the package needs a license");
  const [isCrate, isTheory, isRules] = ["library", "theory", "rules"].map((k) => m.kind === k);
  need(isCrate || isTheory || isRules, `a package's kind is library, theory or rules, not ${quote(m.kind)}`);
  need(isRules === (m.name === "maston/rules"), "maston/rules is the only package of the kind rules");
  if (isRules) need(!m.rules, "toolchain.rules is for libraries and theories");
  else {
    need(m.rules, "toolchain.rules has to be the version of maston/rules that builds the package");
    parseVersion(m.rules);
  }
  need(isTheory || m.antt.length === 0, "toolchain.antt is only for a theory");
  need(
    m.antt.every((it) => ANTT_LIBRARIES.has(it)) && new Set(m.antt).size === m.antt.length,
    `toolchain.antt lists some of ${[...ANTT_LIBRARIES.keys()].join(", ")}, each once`,
  );
  need(
    isCrate || Object.keys({ ...m.dependencies, ...m.testDependencies }).length === 0,
    `a ${m.kind} can't depend on a crate, only on theories`,
  );
  need(!isRules || Object.keys({ ...m.theories, ...m.build }).length === 0, "the rules have no theories or [build]");
  need(COMMIT.test(m.rattle), "toolchain.rattle has to be a full commit of the Rattle repository");
  need(!m.repository || m.repository.startsWith("https://"), "the repository has to be an https URL");
  need(m.keywords.length <= 8, "at most 8 keywords");
  need(
    m.keywords.every((k) => typeof k === "string" && KEYWORD.test(k)),
    "a keyword has lowercase letters, digits and `-`",
  );
  for (const [name, version] of Object.entries(m.theories)) {
    need(NAME.test(name), `the theory ${quote(name)} isn't SCOPE/CRATE`);
    need(typeof version === "string", `the version of ${name} has to be a string`);
    parseVersion(version);
    need(name !== m.name, `${name} can't depend on itself`);
    need(!Object.hasOwn({ ...m.dependencies, ...m.testDependencies }, name), `${name} is both a crate and a theory`);
  }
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
    need(kind !== undefined && (isCrate || key === "axioms"), `[build] doesn't take \`${key}\``);
    const ok =
      kind === "bool" ? typeof value === "boolean" : kind === "int" ? Number.isSafeInteger(value) : Array.isArray(value);
    need(ok, `build.${key} has to be a ${kind}`);
    if (Array.isArray(value)) {
      need(
        value.every((v) => typeof v === "string" && SAFE_STRING.test(v)),
        `build.${key} has a bad name in it`,
      );
      need(isCrate || value.every((v: string) => v.includes(".")), "a theory's axioms are whole names, like Prim.Axiom.lem");
    }
  }
  need(isCrate || m.std, "build.std is only for a crate");
  return m;
}

/** A manifest from its fields, with the defaults filled in, checked. */
export function manifest(
  fields: Partial<Manifest> & Pick<Manifest, "name" | "version" | "description" | "license" | "rattle">,
): Manifest {
  const kind = fields.kind ?? "library";
  const antt = fields.antt ?? [];
  const inOrder = [...ANTT_LIBRARIES.keys()].filter((it) => antt.includes(it));
  return check({
    name: fields.name,
    version: fields.version,
    description: fields.description,
    license: fields.license,
    rattle: fields.rattle,
    repository: fields.repository ?? "",
    keywords: fields.keywords ?? [],
    kind,
    rules: fields.rules ?? (kind === "rules" ? "" : RULES_VERSION),
    // `check` has to see what isn't one of them, or is there twice.
    antt: inOrder.length === antt.length ? inOrder : antt,
    std: fields.std ?? true,
    dependencies: fields.dependencies ?? {},
    testDependencies: fields.testDependencies ?? {},
    theories: fields.theories ?? {},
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
  if (text.startsWith("\ufeff")) throw new ManifestError("maston.toml doesn't parse: it starts with a byte order mark");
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
          throw new ManifestError(`maston.toml doesn't parse: \`${escape}\` is not an escape`);
        }
      }
    } else if (t === "[" || t === "{") open.push(t);
    else if (t === "]" || t === "}") {
      if (t === "}" && last === ",") throw new ManifestError("maston.toml doesn't parse: a comma before `}`");
      open.pop();
    } else if (t === "\n" || t.startsWith("#")) {
      if (open.at(-1) === "{") throw new ManifestError("maston.toml doesn't parse: an inline table is over one line");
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
    throw new ManifestError(`maston.toml doesn't parse: ${e instanceof Error ? e.message : String(e)}`);
  }
  const known = ["package", "toolchain", "dependencies", "test-dependencies", "theories", "build"];
  const extraTables = Object.keys(data).filter((k) => !known.includes(k));
  if (extraTables.length) throw new ManifestError(`maston.toml has an unknown table: ${list(extraTables)}`);
  if (!Object.values(data).every(isTable)) throw new ManifestError("maston.toml has a value where a table belongs");
  const table = (name: string): Table => (Object.hasOwn(data, name) ? (data[name] as Table) : {});

  const toolchain = table("toolchain");
  const extraTool = Object.keys(toolchain).filter((k) => !["rattle", "rules", "antt"].includes(k));
  if (extraTool.length) throw new ManifestError(`[toolchain] has an unknown key: ${list(extraTool)}`);
  const pkg = table("package");
  const fields = ["name", "version", "description", "license", "repository", "keywords", "kind"];
  const extra = Object.keys(pkg).filter((k) => !fields.includes(k));
  if (extra.length) throw new ManifestError(`[package] has an unknown key: ${list(extra)}`);
  const missing = ["name", "version", "description", "license"].filter((k) => !Object.hasOwn(pkg, k));
  if (missing.length) throw new ManifestError(`[package] needs ${list(missing)}`);

  // `check` refuses what a kind doesn't have, but can't see it if it's empty or the default.
  const kind = pkg["kind"] ?? "library";
  const refuse = (where: Table, keys: string[], show: (key: string) => string) => {
    const isUsual = (it: unknown) => it === "" || it === true || (typeof it === "object" && !Object.keys(it ?? {}).length);
    const found = keys.find((it) => Object.hasOwn(where, it) && isUsual(where[it]));
    if (found !== undefined) throw new ManifestError(`a package of kind ${String(kind)} doesn't take ${show(found)}`);
  };
  const inToolchain = (key: string) => `toolchain.${key}`;
  if (kind === "library") refuse(toolchain, ["antt"], inToolchain);
  else {
    refuse(data, ["dependencies", "test-dependencies"], (key) => `[${key}]`);
    refuse(table("build"), ["std"], (key) => `build.${key}`);
  }
  if (kind === "rules") {
    refuse(toolchain, ["rules", "antt"], inToolchain);
    refuse(data, ["theories", "build"], (key) => `[${key}]`);
  }

  const build = table("build");
  const std = Object.hasOwn(build, "std") ? build["std"] : true;
  const keywords = Object.hasOwn(pkg, "keywords") ? pkg["keywords"] : [];
  const dependencies = table("dependencies");
  const testDependencies = table("test-dependencies");
  const theories = table("theories");
  const antt = Object.hasOwn(toolchain, "antt") ? toolchain["antt"] : [];
  if (pkg["kind"] === "theory" && !Object.hasOwn(toolchain, "antt")) {
    throw new ManifestError("a theory needs toolchain.antt, the list of AnTT's own libraries that it uses");
  }
  const strings = [
    ...Object.entries(pkg).filter(([k]) => k !== "keywords").map(([, v]) => v),
    ...Object.values(dependencies),
    ...Object.values(testDependencies),
    ...Object.values(theories),
    Object.hasOwn(toolchain, "rattle") ? toolchain["rattle"] : "",
    Object.hasOwn(toolchain, "rules") ? toolchain["rules"] : "",
  ];
  if (!strings.every((s) => typeof s === "string") || !Array.isArray(keywords) || !Array.isArray(antt) || typeof std !== "boolean") {
    throw new ManifestError("maston.toml has a value of the wrong type");
  }
  return manifest({
    ...(pkg as Pick<Manifest, "name" | "version" | "description" | "license">),
    rattle: (toolchain["rattle"] ?? "") as string,
    rules: (toolchain["rules"] ?? "") as string,
    antt: antt as string[],
    std,
    dependencies: dependencies as Record<string, string>,
    testDependencies: testDependencies as Record<string, string>,
    theories: theories as Record<string, string>,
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

/** The canonical maston.toml, which is what an archive holds. */
export function toToml(m: Manifest): string {
  const lines = ["[package]"];
  for (const key of ["name", "version", "description", "license", "repository", "keywords"] as const) {
    if (m[key].length) lines.push(`${key} = ${toml(m[key])}`);
  }
  lines.push(`kind = ${toml(m.kind)}`, "", "[toolchain]", `rattle = ${toml(m.rattle)}`);
  if (m.rules) lines.push(`rules = ${toml(m.rules)}`);
  if (m.kind === "theory") lines.push(`antt = ${toml(m.antt)}`);
  const tables = [["dependencies", m.dependencies], ["test-dependencies", m.testDependencies], ["theories", m.theories]] as const;
  for (const [title, deps] of tables) {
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
  if (m.rules) lines.push(`bazel_dep(name = "maston.rules", version = "${m.rules}")`);
  for (const [name, version] of sorted(needs(m))) {
    lines.push(`bazel_dep(name = "${moduleName(name)}", version = "${version}")`);
  }
  return lines.join("\n") + "\n";
}

const label = (pkg: string): string => `@${moduleName(pkg)}//:${crateName(pkg)}`;

export function buildBazel(m: Manifest): string {
  if (m.kind === "rules") return 'exports_files(["defs.bzl"])\n';
  const labels = (deps: Record<string, string>): string[] => Object.keys(deps).sort(byCodePoint).map(label);
  const show = (value: boolean | number | string[]): string => {
    if (Array.isArray(value)) return `[${value.map((v) => `"${v}"`).join(", ")}]`;
    if (typeof value === "boolean") return value ? "True" : "False";
    return String(value);
  };
  const attributes: [string, string][] = [
    ["name", `"${crateName(m.name)}"`],
    ["visibility", '["//visibility:public"]'],
  ];
  const list = (name: string, value: string[]): void => {
    if (value.length) attributes.push([name, show(value)]);
  };
  const isTheory = m.kind === "theory";
  if (isTheory) {
    attributes.push(["library_name", `"${libraryName(m.name)}"`], ["folder", `"theories/${m.name}"`]);
  } else {
    attributes.push(["deps", show([...labels(m.dependencies), ...(m.std ? ["@rattle//library/std"] : [])])]);
    list("test_deps", labels(m.testDependencies));
  }
  list("theories", labels(m.theories));
  list("toolchain", m.antt.filter((it) => EXTRA_LIBRARIES.includes(it)).map((it) => `@rattle//antt:${it}`));
  for (const [k, v] of sorted(m.build)) {
    if (!isTheory || (v as string[]).length) attributes.push([k, show(v)]);
  }
  const rule = isTheory ? "antt_theory" : "rattle_library";
  const body = attributes.map(([k, v]) => `    ${k} = ${v},\n`).join("");
  return `load("@maston.rules//:defs.bzl", "${rule}")\n\n${rule}(\n${body})\n`;
}

/** AnTT's project file for a theory. `mount` says where AnTT's folder is, and where that of another theory is. */
export function anttProject(m: Manifest, mount: { antt: string; theory: (pkg: string) => string }): string {
  const mounts = Object.fromEntries([
    ...m.antt.map((it) => [it, `${mount.antt}/${ANTT_LIBRARIES.get(it)}`]),
    ...Object.keys(m.theories).sort(byCodePoint).map((it) => [libraryName(it), mount.theory(it)]),
  ]);
  const native = m.antt.some((it) => ["native", "reals", "reals_classical"].includes(it));
  const extensions = m.antt.includes("text") ? ["nat", "char", "string"] : native ? ["nat"] : [];
  const axioms = (m.build["axioms"] ?? []) as string[];
  return projectText({ name: libraryName(m.name), mounts, "native-extensions": extensions, axioms });
}

/** A project file's text, without the keys that hold nothing. */
export function projectText(project: Record<string, unknown>): string {
  const kept = Object.entries(project).filter(([, v]) => typeof v !== "object" || v === null || Object.keys(v).length > 0);
  return JSON.stringify(Object.fromEntries(kept), null, 2) + "\n";
}

/** The files that a package has because of its manifest. A theory stands at theories/SCOPE/CRATE, and AnTT at antt. */
export function generated(m: Manifest): Map<string, string> {
  const files = new Map([["MODULE.bazel", moduleBazel(m)], ["BUILD.bazel", buildBazel(m)]]);
  if (m.kind === "theory") {
    files.set("antt-project.json", anttProject(m, { antt: "../../../antt", theory: (it) => `../../${it}` }));
  }
  return files;
}
