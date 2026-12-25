#!/usr/bin/env bun
/**
 * Checks that each crate's README meets docs/CRATES.md's baseline (#234; ported from
 * `tools/python/crate_docs.py`, #829).
 *
 *     bun tools/typescript/src/crate_docs.ts     each crate, its kind, and what its README lacks; exits 1 if any lacks one
 *
 * What is checked is what can be read off the README: that it exists, its title names the crate, and
 * it has the sections that the crate's kind requires; and that a top-level library crate has a proof
 * ledger, `PROOFS.md` (#369), which `tools/typescript/src/proof_ledger.ts` checks. Whether they say anything
 * true is review's job.
 *
 * And every container level of `crates/` (#770): `crates/` itself and any directory between it and a
 * crate that isn't a crate, such as a group's, has a README.md that links each crate or container
 * directly inside it, as `[name](name)` or `[name](name/)`, so that the index can't fall behind; and a
 * group's README links every library under it (`[nat_testing](nat/testing)`), the row docs/CRATES.md's
 * **Listed** asks for.
 */
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { crateDirs } from "../lib/crate_dirs.ts";
import { crates } from "../lib/crate_size.ts";
import { comparePaths, ROOT, SPACE } from "../lib/toolkit.ts";

export type Kind = "library" | "test package" | "binary";

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/** `library`, `test package` or `binary`, as docs/CRATES.md defines them. */
export function kindOf(pkg: string, target: string, root: string = ROOT): Kind {
  const build = readFileSync(join(root, pkg, "BUILD.bazel"), "utf8");
  if (new RegExp(String.raw`rattle_binary\(${SPACE}*name${SPACE}*=${SPACE}*"${escape(target)}"`, "u").test(build) || target.endsWith("_unproved")) {
    return "binary";
  }
  const name = pkg.split("/").filter(Boolean).at(-1) ?? "";
  if (name === "tests" || name === "laws" || pkg.startsWith("tests/conformance")) return "test package";
  return "library";
}

/** Each kind's required parts: a pattern, matched at a line's start where it begins with `^`, and its label. */
export const REQUIRED: Record<Kind, [RegExp, string][]> = {
  library: [
    [/\*\*Use it when:?\*\*/, "**Use it when**"],
    [/\*\*Not for:?\*\*/, "**Not for**"],
    [/^## How it is (checked|tested)/, "## How it is checked"],
    [/^## Pitfalls/, "## Pitfalls"],
  ],
  "test package": [
    [/^## What it checks/, "## What it checks"],
    [/^## Running it/, "## Running it"],
    [/^## How it is (checked|tested)/, "## How it is checked"],
  ],
  binary: [
    [/^## Running it/, "## Running it"],
    [/^## How it is (checked|tested)/, "## How it is checked"],
  ],
};

/** Marks a library doesn't have yet, each with its issue: totality needs loop measures there (#950). */
export const PENDING_MARKS = new Map<string, string[]>();

const MARKS = ["#![total]", "#![never_panics]"];

/** The marks a library's root lacks (docs/CRATES.md, Marks): `rootText` is its src/lib.rt. */
export function markProblems(target: string, rootText: string): string[] {
  // `#![total(derives)]` counts as `#![total]`.
  const has = (mark: string) => rootText.includes(mark.slice(0, -1) + "(") || rootText.includes(mark);
  return MARKS.filter((m) => !has(m) && !(PENDING_MARKS.get(target) ?? []).includes(m)).map(
    (m) => `its root has no \`${m}\` (docs/CRATES.md, Marks; #950)`,
  );
}

/** Whether a package is a top-level crate's (`crate_dirs`), wherever its group puts it (#778). */
export function isTopLevel(pkg: string): boolean {
  return new Set(crateDirs().values()).has(pkg);
}

/** Python's `re.search(pattern, text, re.M)`: `^` matches only at the text's start and after `\n`. */
const searchM = (re: RegExp, text: string) => text.split("\n").some((line) => re.test(line));

const WHITESPACE = new RegExp(`^${SPACE}$`, "u");

/** What a crate's README lacks; `kind` and `topLevel` default to the crate's own. */
export function problems(pkg: string, target: string, opts: { root?: string; kind?: Kind; topLevel?: boolean } = {}): string[] {
  const root = opts.root ?? ROOT;
  const readme = join(root, pkg, "README.md");
  if (!existsSync(readme)) return ["no README.md"];
  const text = readFileSync(readme, "utf8");
  const kind = opts.kind ?? kindOf(pkg, target, root);
  const found: string[] = [];
  const title = text.split("\n", 1)[0] ?? "";
  const head = `# ${target}: `;
  // Python's `^# TARGET: \S`: a character that isn't whitespace follows the colon's space.
  const after = title.startsWith(head) ? title.codePointAt(head.length) : undefined;
  if (after === undefined || WHITESPACE.test(String.fromCodePoint(after))) found.push(`the title isn't \`# ${target}: what it is\``);
  for (const [pattern, label] of REQUIRED[kind]) if (!searchM(pattern, text)) found.push(`no ${label}`);
  if (kind === "library" && (opts.topLevel ?? isTopLevel(pkg)) && !existsSync(join(root, pkg, "PROOFS.md"))) {
    found.push("no PROOFS.md (the crate's proof ledger, #369)");
  }
  if (target.endsWith("_unproved") && !(text.split("\n## ")[0] ?? "").toLowerCase().includes("unproved")) {
    found.push("an _unproved crate's summary doesn't say why it is unproved");
  }
  return found;
}

const parentOf = (p: string) => (p.includes("/") ? p.slice(0, p.lastIndexOf("/")) : ".");
const nameOf = (p: string) => p.slice(p.lastIndexOf("/") + 1);

/**
 * The container directories of `crates/` (#770), each with the names directly inside it that hold
 * crates: `crates` itself, and each directory between it and a crate that isn't a package itself.
 */
export function containers(packages: Iterable<string>): Map<string, Set<string>> {
  const pk = new Set([...packages].map((p) => p.replace(/\/+$/, "")));
  const top = "crates";
  const out = new Map<string, Set<string>>();
  for (const p of pk) {
    if (p.split("/")[0] !== "crates" || p === top) continue;
    let child = p;
    let parent = parentOf(p);
    while (!pk.has(parent)) {
      const names = out.get(parent) ?? new Set<string>();
      names.add(nameOf(child));
      out.set(parent, names);
      if (parent === top || parent === ".") break;
      child = parent;
      parent = parentOf(parent);
    }
  }
  return out;
}

/** What a container's README lacks: the file, or a link to each child. */
export function containerProblems(text: string | null, children: Iterable<string>): string[] {
  if (text === null) return ["no README.md"];
  return [...children]
    .sort()
    .filter((c) => !text.includes(`](${c})`) && !text.includes(`](${c}/)`))
    .map((c) => `doesn't link ${c}`);
}

/**
 * The libraries a group's README doesn't link (#778): each library package under `crates/GROUP/` needs
 * `](PATH)` or `](PATH/)` in that group's README, PATH relative to the group.
 */
export function unlisted(libraries: Iterable<string>, readmeTexts: Map<string, string>): string[] {
  const out: string[] = [];
  for (const pkg of [...libraries].sort(comparePaths)) {
    const parts = pkg.split("/").filter(Boolean);
    if (parts.length < 3 || parts[0] !== "crates") continue;
    const group = parts[1] ?? "";
    const rel = parts.slice(2).join("/");
    const text = readmeTexts.get(group);
    if (text !== undefined && !text.includes(`](${rel})`) && !text.includes(`](${rel}/)`)) {
      out.push(`${parts.slice(0, 2).join("/")}/README.md doesn't list ${parts.join("/")}`);
    }
  }
  return out;
}

const readIf = (path: string) => (existsSync(path) ? readFileSync(path, "utf8") : null);

export function main(): number {
  let bad = 0;
  const all = crates();
  const libraries = all.filter((c) => kindOf(c.pkg, c.target) === "library").map((c) => c.pkg);
  const texts = new Map<string, string>();
  for (const pkg of libraries) {
    const parts = pkg.split("/");
    if (parts.length >= 3) {
      const text = readIf(join(ROOT, parts.slice(0, 2).join("/"), "README.md"));
      if (text !== null) texts.set(parts[1] ?? "", text);
    }
  }
  for (const problem of unlisted(libraries, texts)) {
    console.log(`${problem.padEnd(48)} index`);
    bad += 1;
  }
  const levels = [...containers(all.map((c) => c.pkg))].sort(([a], [b]) => comparePaths(a, b));
  for (const [container, children] of levels) {
    const found = containerProblems(readIf(join(ROOT, container, "README.md")), children);
    console.log(`${(container + "/").padEnd(34)} ${"container".padEnd(13)} ${found.length ? found.join("; ") : "ok"}`);
    if (found.length) bad += 1;
  }
  const sorted = [...all].sort((a, b) => comparePaths(a.pkg, b.pkg) || (a.target < b.target ? -1 : a.target > b.target ? 1 : 0));
  for (const { pkg, target } of sorted) {
    const kind = kindOf(pkg, target);
    const found = problems(pkg, target, { kind });
    if (kind === "library") {
      const root = ["lib.rt", "main.rt"].map((n) => join(ROOT, pkg, "src", n)).find((r) => existsSync(r));
      if (root !== undefined) found.push(...markProblems(target, readFileSync(root, "utf8")));
    }
    console.log(`${pkg.padEnd(34)} ${kind.padEnd(13)} ${found.length ? found.join("; ") : "ok"}`);
    if (found.length) bad += 1;
  }
  if (bad) console.error(`${bad} crate(s) don't meet docs/CRATES.md's baseline`);
  return bad ? 1 : 0;
}

if (import.meta.main) process.exit(main());
