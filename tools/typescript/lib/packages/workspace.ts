/**
 * Packages from a repository of many crates and AnTT libraries, by its maston-workspace.toml and what builds them:
 * a crate's BUILD.bazel, and an AnTT library's antt-project.json.
 */
import { existsSync, readFileSync, realpathSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, isAbsolute, join, resolve } from "node:path";

import {
  ANTT_LIBRARIES,
  anttProject,
  BUILD_KEYS,
  byCodePoint,
  crateName,
  libraryName,
  type Manifest,
  manifest,
  ManifestError,
  needs,
  strip,
} from "./manifest.ts";

/** A literal of Starlark. */
type Value = string | number | boolean | null | Value[] | Map<string | number, Value>;

interface Token {
  kind: "name" | "string" | "number" | "punct" | "end";
  text: string;
  /** A string's prefix: `r`, `b`, `f`, or none. */
  prefix?: string;
}

/** The tokens of a Starlark file: enough to know where its strings and comments are. */
function tokens(source: string, file: string): Token[] {
  const pattern =
    /(?<skip>[ \t\r\n\f]+|#[^\n]*|\\\r?\n)|(?<prefix>[rRbBfF]{0,2})(?<string>"""(?:\\[\s\S]|[^\\])*?"""|'''(?:\\[\s\S]|[^\\])*?'''|"(?!"")(?:\\[\s\S]|[^"\\\n])*"|'(?!'')(?:\\[\s\S]|[^'\\\n])*')|(?<number>\.?[0-9](?:[eE][+-]|[\p{L}\p{N}_.])*)|(?<name>[\p{L}_][\p{L}\p{N}_]*)|(?<punct>\*\*|[^"'])/gu;
  const out: Token[] = [];
  let end = 0;
  for (const m of source.matchAll(pattern)) {
    if (m.index !== end) break;
    end = m.index + m[0].length;
    const g = m.groups!;
    if (g["string"] !== undefined) out.push({ kind: "string", text: g["string"], prefix: g["prefix"]!.toLowerCase() });
    else if (g["number"] !== undefined) out.push({ kind: "number", text: g["number"] });
    else if (g["name"] !== undefined) out.push({ kind: "name", text: g["name"] });
    else if (g["punct"] !== undefined) out.push({ kind: "punct", text: g["punct"] });
  }
  if (end !== source.length) {
    throw new ManifestError(`${file}: a string isn't closed, at line ${source.slice(0, end).split("\n").length}`);
  }
  return out;
}

const ESCAPES: Record<string, string> = {
  "\\": "\\", "'": "'", '"': '"', a: "\x07", b: "\b", f: "\f", n: "\n", r: "\r", t: "\t", v: "\v", "\n": "",
};

/** What a string token stands for, or `undefined` if it isn't a plain string. */
function stringValue(token: Token): string | undefined {
  const quotes = token.text.startsWith('"""') || token.text.startsWith("'''") ? 3 : 1;
  const body = token.text.slice(quotes, -quotes).replaceAll("\r\n", "\n");
  if (token.prefix === "r") return body;
  if (token.prefix) return undefined;
  let ok = true;
  const value = body.replace(/\\(x[0-9a-fA-F]{2}|u[0-9a-fA-F]{4}|[0-7]{1,3}|[\s\S])/g, (_, e: string) => {
    if (e.length > 1 && (e[0] === "x" || e[0] === "u")) return String.fromCharCode(parseInt(e.slice(1), 16));
    if (/^[0-7]/.test(e)) return String.fromCharCode(parseInt(e, 8));
    const c = Object.hasOwn(ESCAPES, e) ? ESCAPES[e] : undefined;
    if (c === undefined) ok = false;
    return c ?? "";
  });
  return ok ? value : undefined;
}

/** Reads the arguments of one call, from the token after its `(`. */
class Call {
  constructor(
    private readonly all: Token[],
    private at: number,
    private readonly file: string,
    private readonly kind: string,
  ) {}

  private refuse(): never {
    throw new ManifestError(`${this.file} has a ${this.kind} that isn't written out in literals`);
  }

  private next(): Token {
    return this.all[this.at++] ?? { kind: "end", text: "" };
  }

  private is(punct: string): boolean {
    const token = this.all[this.at];
    return token?.kind === "punct" && token.text === punct;
  }

  private expect(punct: string): void {
    if (!this.is(punct)) this.refuse();
    this.at += 1;
  }

  /** Items up to `close`, with commas between them and perhaps one after the last. */
  private items(close: string, item: () => void): void {
    while (!this.is(close)) {
      item();
      if (!this.is(close)) this.expect(",");
    }
    this.at += 1;
  }

  arguments(): Map<string, Value> {
    const out = new Map<string, Value>();
    this.items(")", () => {
      const name = this.next();
      if (name.kind !== "name" || out.has(name.text)) this.refuse();
      this.expect("=");
      out.set(name.text, this.value(0));
    });
    return out;
  }

  private value(depth: number): Value {
    if (depth > 100) this.refuse();
    const token = this.next();
    if (token.kind === "string") return stringValue(token) ?? this.refuse();
    if (token.kind === "number") return this.integer(token.text);
    if (token.kind === "name") {
      if (token.text === "True") return true;
      if (token.text === "False") return false;
      if (token.text === "None") return null;
      this.refuse();
    }
    if (token.text === "-") {
      const digits = this.next();
      if (digits.kind !== "number") this.refuse();
      return -this.integer(digits.text);
    }
    if (token.text === "[") {
      const out: Value[] = [];
      this.items("]", () => out.push(this.value(depth + 1)));
      return out;
    }
    if (token.text === "{") {
      const out = new Map<string | number, Value>();
      this.items("}", () => {
        const key = this.value(depth + 1);
        if ((typeof key !== "string" && typeof key !== "number") || out.has(key)) this.refuse();
        this.expect(":");
        out.set(key, this.value(depth + 1));
      });
      return out;
    }
    return this.refuse();
  }

  private integer(text: string): number {
    if (!/^(?:0+|[1-9][0-9]*|0[xX][0-9a-fA-F]+|0[oO][0-7]+)$/.test(text)) this.refuse();
    const n = Number(text);
    return Number.isSafeInteger(n) ? n : this.refuse();
  }
}

/** The arguments of the file's `kind`, such as a `rattle_library`, named `target`. They have to be literals. */
function rule(file: string, kind: string, target: string): Map<string, Value> {
  const all = tokens(readFileSync(file, "utf8"), file);
  for (const [i, token] of all.entries()) {
    if (token.kind !== "name" || token.text !== kind || all[i + 1]?.text !== "(") continue;
    const before = all[i - 1]?.text;
    if (before === "def" || before === ".") continue;
    const found = new Call(all, i + 2, file, kind).arguments();
    if (found.get("name") === target) return found;
  }
  throw new ManifestError(`${file} has no ${kind} named ${target}`);
}

type Table = Record<string, unknown>;

function table(value: unknown, what: string): Table {
  if (typeof value !== "object" || value === null || Object.getPrototypeOf(value) !== Object.prototype) {
    throw new ManifestError(`${what} has to be a table`);
  }
  return value as Table;
}

const own = (t: Table, key: string): unknown => (Object.hasOwn(t, key) ? t[key] : undefined);

function text(value: unknown, what: string): string {
  if (typeof value !== "string") throw new ManifestError(`${what} has to be a string`);
  return value;
}

function strings(value: unknown, what: string): string[] {
  if (!Array.isArray(value) || !value.every((v) => typeof v === "string")) {
    throw new ManifestError(`${what} has to be a list of strings`);
  }
  return value;
}

/** The members of a maston-workspace.toml, each read from its BUILD.bazel. */
export class Workspace {
  readonly settings: Table;
  readonly root: string;
  /** Each member's folder. */
  readonly members: Map<string, string>;
  /** The members that are AnTT libraries. */
  readonly theories: Set<string>;
  readonly licenses: string[];
  private readonly details: Table;
  private readonly std: string;
  private readonly crates = new Map<string, string>();

  constructor(file: string) {
    let data: Table;
    try {
      data = Bun.TOML.parse(readFileSync(file, "utf8")) as Table;
    } catch (e) {
      if (!(e instanceof SyntaxError)) throw e;
      throw new ManifestError(`${file} doesn't parse: ${e.message}`);
    }
    this.settings = table(own(data, "workspace") ?? {}, `${file}: [workspace]`);
    const missing = ["license", "rattle", "scope", "version"].filter((k) => !Object.hasOwn(this.settings, k));
    if (missing.length) throw new ManifestError(`${file}: [workspace] needs ${missing.join(", ")}`);
    if (!["members", "theories"].some((it) => Object.hasOwn(data, it))) {
      throw new ManifestError(`${file} has no [members] or [theories]`);
    }
    let root = text(own(this.settings, "root") ?? ".", `${file}: root`);
    if (root === "~" || root.startsWith("~/")) root = homedir() + root.slice(1);
    const joined = isAbsolute(root) ? root : resolve(dirname(file), root);
    this.root = existsSync(joined) ? realpathSync(joined) : joined;
    this.members = new Map();
    const theories = table(own(data, "theories") ?? {}, `${file}: [theories]`);
    for (const [title, members] of [["members", table(own(data, "members") ?? {}, `${file}: [members]`)], ["theories", theories]] as const) {
      for (const [name, value] of Object.entries(members)) {
        const path = text(value, `${file}: ${title}.${name}`);
        if (this.members.has(name)) throw new ManifestError(`${file}: ${name} is both a member and a theory`);
        this.members.set(name, resolve(this.root, path));
        this.crates.set(`//${path}`, name);
      }
    }
    this.theories = new Set(Object.keys(theories));
    this.details = table(own(data, "details") ?? {}, `${file}: [details]`);
    this.std = text(own(this.settings, "bazel_std") ?? "@rattle//library/std", `${file}: bazel_std`);
    this.licenses = strings(own(this.settings, "license_files") ?? [], `${file}: license_files`).map((p) =>
      resolve(this.root, p),
    );
  }

  private crateOf(label: string): string {
    const colon = label.indexOf(":");
    const pkg = colon < 0 ? label : label.slice(0, colon);
    const target = colon < 0 ? "" : label.slice(colon + 1);
    const crate = this.crates.get(pkg);
    if (crate === undefined || (target || pkg.slice(pkg.lastIndexOf("/") + 1)) !== crate) {
      throw new ManifestError(`${label} isn't a member of the workspace, so nothing published can depend on it`);
    }
    return crate;
  }

  private detail(crate: string): Table {
    return table(own(this.details, crate) ?? {}, `details.${crate}`);
  }

  manifest(crate: string): Manifest {
    const folder = this.members.get(crate);
    if (folder === undefined) throw new ManifestError(`${crate} isn't a member of the workspace`);
    const scope = text(this.settings["scope"], "workspace.scope");
    const version = text(this.settings["version"], "workspace.version");
    const details = this.detail(crate);
    const versionOf = (c: string): string => text(own(this.detail(c), "version") ?? version, `details.${c}.version`);
    const common = {
      name: `${scope}/${crate}`,
      version: versionOf(crate),
      description: text(
        own(details, "description") ||
          readmeTitle(folder) ||
          `The ${crate} ${this.theories.has(crate) ? "library" : "crate"} of ${scope}`,
        `details.${crate}.description`,
      ),
      license: text(this.settings["license"], "workspace.license"),
      repository: text(own(this.settings, "repository") ?? "", "workspace.repository"),
      keywords: strings(own(details, "keywords") ?? [], `details.${crate}.keywords`),
      rattle: text(this.settings["rattle"], "workspace.rattle"),
    };
    const versions = (names: string[]) => Object.fromEntries(names.map((c) => [`${scope}/${c}`, versionOf(c)]));
    if (this.theories.has(crate)) return this.theory(crate, folder, common, versions);

    const file = join(folder, "BUILD.bazel");
    const args = rule(file, "rattle_library", crate);
    const extra = [...args.keys()].filter(
      (k) => !BUILD_KEYS.has(k) && !["name", "visibility", "deps", "test_deps", "logic"].includes(k),
    );
    if (extra.length) {
      throw new ManifestError(`${crate} sets ${extra.sort(byCodePoint).join(", ")}, which maston can't package yet`);
    }
    const packages = (labels: string[]): Record<string, string> =>
      versions(labels.filter((label) => label !== this.std).map((label) => this.crateOf(label)));
    const logic = args.get("logic");
    const theories = logic === undefined ? [] : this.libraries(file, text(logic, `${crate}: logic`));

    const deps = strings(args.get("deps") ?? [], `${crate}: deps`);
    const dependencies = packages(deps);
    const tests = packages(strings(args.get("test_deps") ?? [], `${crate}: test_deps`));
    return manifest({
      ...common,
      std: deps.includes(this.std),
      dependencies,
      testDependencies: Object.fromEntries(Object.entries(tests).filter(([k]) => !Object.hasOwn(dependencies, k))),
      theories: versions(theories),
      build: Object.fromEntries([...args].filter(([k]) => BUILD_KEYS.has(k))) as Manifest["build"],
    });
  }

  /** The members among the libraries of a crate's `logic`, which has to be a rattle_logic of the same file. */
  private libraries(file: string, label: string): string[] {
    if (!label.startsWith(":")) throw new ManifestError(`${file}: a logic of another package, ${label}, can't be packaged`);
    const args = rule(file, "rattle_logic", label.slice(1));
    const found = args.get("libraries");
    if (args.has("base") || !(found instanceof Map)) {
      throw new ManifestError(`${file}: ${label} has to list its libraries, and no base`);
    }
    return [...found].map(([target, name]) => {
      const theory = this.crateOf(String(target));
      if (!this.theories.has(theory)) throw new ManifestError(`${file}: ${theory} isn't under [theories], so ${label} can't have it`);
      const wanted = libraryName(`${text(this.settings["scope"], "workspace.scope")}/${theory}`);
      if (name !== wanted) throw new ManifestError(`${file}: ${String(target)} has to be named ${wanted}, as its package will be`);
      return theory;
    });
  }

  /** The manifest of an AnTT library, by its project file. */
  private theory(
    crate: string,
    folder: string,
    common: Pick<Manifest, "name" | "version" | "description" | "license" | "rattle">,
    versions: (names: string[]) => Record<string, string>,
  ): Manifest {
    const file = join(folder, "antt-project.json");
    const project = readProject(file);
    const antt: string[] = [];
    const theories: string[] = [];
    for (const [path, value] of Object.entries(table(own(project, "mounts") ?? {}, `${file}: mounts`))) {
      const place = resolve(folder, text(value, `${file}: mounts.${path}`));
      const to = existsSync(place) ? realpathSync(place) : place;
      const member = [...this.theories].find((it) => {
        const at = this.members.get(it) as string;
        return existsSync(at) && realpathSync(at) === to;
      });
      if (member !== undefined && path === libraryName(`${text(this.settings["scope"], "workspace.scope")}/${member}`)) {
        theories.push(member);
      } else if (member === undefined && to.endsWith(`/${ANTT_LIBRARIES.get(path)}`)) antt.push(path);
      else throw new ManifestError(`${file} mounts ${path}, which is neither AnTT's nor a member under its package's name`);
    }
    // The extension `nat` needs no library, but a manifest has it by way of `native`, whose mount changes nothing else.
    const extensions = strings(own(project, "native-extensions") ?? [], `${file}: native-extensions`);
    if (extensions.includes("nat") && !antt.some((it) => it !== "std")) antt.push("native");
    const m = manifest({
      ...common,
      kind: "theory",
      antt,
      theories: versions(theories),
      build: Object.hasOwn(project, "axioms") ? { axioms: strings(project["axioms"], `${file}: axioms`) } : {},
    });
    checkProject(file, project, m);
    return m;
  }

  /** The members, each after those that it depends on. */
  inOrder(): string[] {
    const done = new Set<string>();
    const order: string[] = [];
    const visit = (crate: string, above: string[]): void => {
      if (above.includes(crate)) throw new ManifestError(`these crates depend on each other: ${above.join(", ")}`);
      if (done.has(crate)) return;
      const m = this.manifest(crate);
      for (const name of Object.keys(needs(m)).sort(byCodePoint)) {
        visit(crateName(name), [...above, crate]);
      }
      done.add(crate);
      order.push(crate);
    };
    for (const crate of this.members.keys()) visit(crate, []);
    return order;
  }
}

function readProject(file: string): Table {
  try {
    return table(JSON.parse(readFileSync(file, "utf8")), file);
  } catch (e) {
    if (e instanceof SyntaxError) throw new ManifestError(`${file} doesn't parse: ${e.message}`);
    throw e;
  }
}

/** Refuses a project file that says something which the package's own, made from its manifest, wouldn't. */
function checkProject(file: string, project: Table, m: Manifest): void {
  const made = JSON.parse(anttProject(m, { antt: "", theory: () => "" })) as Table;
  if (project["name"] !== made["name"]) {
    throw new ManifestError(`${file}: the library of ${m.name} has to be named ${String(made["name"])}, also in its texts`);
  }
  const listed = (it: Table): string => strings(own(it, "native-extensions") ?? [], `${file}: native-extensions`).sort().join(", ");
  if (listed(project) && listed(project) !== listed(made)) {
    throw new ManifestError(`${file} has the native extensions ${listed(project)}, and what it mounts gives ${listed(made) || "none"}`);
  }
  const extra = Object.keys(project).filter((k) => !["name", "mounts", "native-extensions", "axioms", "edition"].includes(k));
  if (extra.length || (project["edition"] ?? "1") !== "1") {
    throw new ManifestError(`${file} has ${extra.join(", ") || "another edition"}, which maston can't package yet`);
  }
}

/** `# nat: natural numbers of any size` gives what follows the colon. */
export function readmeTitle(folder: string): string {
  const readme = join(folder, "README.md");
  if (!existsSync(readme) || !statSync(readme).isFile()) return "";
  const line = readFileSync(readme, "utf8").split(/[\n\r\v\f\x1c-\x1e\x85\u2028\u2029]/)[0]!;
  const first = line.replace(/^[# ]+/, "");
  const colon = first.indexOf(": ");
  const title = strip((colon < 0 ? first : first.slice(colon + 2)).replaceAll("`", ""));
  const head = title ? String.fromCodePoint(title.codePointAt(0)!) : "";
  return head.toUpperCase() + title.slice(head.length);
}
