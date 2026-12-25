#!/usr/bin/env bun
/**
 * The version tags on spec definitions (#1542; docs/design/fidelity.md, "Version as data"). A spec
 * definition whose behaviour is specific to one Julia, so that another version would make it read
 * otherwise, says so in its comment: `julia>=1.14`, with the reason after it. The tag is greppable, and
 * the bump playbook (docs/julia-bump.md) updates the tags of what a bump changes.
 *
 *     bun tools/typescript/src/version_tags.ts      list every tag: its version, place and definition
 *
 * It exits 1, with each problem, if a tag is malformed (`julia >= 1.14`, `julia≥1.14`, or a version
 * with a patch, `julia>=1.14.0`: behaviour is tagged by minor version), if it names a version newer than
 * the reference's (`tools/reference_julia`), or if no definition follows its comment.
 */
import { read, tracked } from "../lib/repo.ts";
import { referenceJulia } from "../lib/toolkit.ts";

/** One tag: where it is, the minor version it names, the definition it tags, and its line's text. */
export type Tag = { path: string; line: number; version: string; name: string; text: string };

const TAG = /\bjulia>=(\d+)\.(\d+)(?!\.?\d)/;
/** What a mistyped tag looks like: `julia` near a `>=`, `≥`, or a version with a patch. */
const NEAR = /\bjulia\s*(?:>=|≥|>\s+=)\s*\d/;

/** The name a definition line defines: `abbrev pub f : …` gives `f`, `data T : …` gives `T`. */
export function defined(line: string): string | null {
  const words = line.trim().split(/\s+/).filter((w) => !["abbrev", "pub", "data", "record", "postulate", "opaque", "private"].includes(w));
  const w = words[0];
  if (w === undefined || w.startsWith("--") || w === ":") return null;
  return w;
}

/** The tags of one `.antt` file, and its problems. */
export function tagsIn(path: string, text: string): { tags: Tag[]; problems: string[] } {
  const lines = text.split("\n");
  const tags: Tag[] = [];
  const problems: string[] = [];
  lines.forEach((l, i) => {
    const comment = l.indexOf("--");
    const m = TAG.exec(l);
    const near = NEAR.exec(l);
    if (!m) {
      if (near) problems.push(`${path}:${i + 1}: a malformed tag: write \`julia>=MAJOR.MINOR\` with no patch, as \`julia>=1.14\``);
      return;
    }
    if (comment < 0 || comment > m.index) {
      problems.push(`${path}:${i + 1}: a tag outside a comment`);
      return;
    }
    let k = i + 1;
    while (k < lines.length && ((lines[k] ?? "").trim() === "" || (lines[k] ?? "").trim().startsWith("--"))) k++;
    const name = k < lines.length ? defined(lines[k] ?? "") : null;
    if (name === null) {
      problems.push(`${path}:${i + 1}: a tag with no definition after its comment`);
      return;
    }
    tags.push({ path, line: i + 1, version: `${m[1]}.${m[2]}`, name, text: l.trim() });
  });
  return { tags, problems };
}

/** Whether minor version `a` (`1.15`) is newer than `b` (`1.14`, or `1.14.0-rc1`, read as its minor). */
export function newer(a: string, b: string): boolean {
  const [am, an] = a.split(".").map((w) => parseInt(w, 10));
  const [bm, bn] = b.split(".").map((w) => parseInt(w, 10));
  return (am ?? 0) > (bm ?? 0) || ((am ?? 0) === (bm ?? 0) && (an ?? 0) > (bn ?? 0));
}

export function main(): number {
  const files = tracked("*.antt");
  const reference = referenceJulia();
  const all: Tag[] = [];
  const problems: string[] = [];
  for (const f of files) {
    const got = tagsIn(f, read(f));
    all.push(...got.tags);
    problems.push(...got.problems);
  }
  for (const t of all) {
    if (newer(t.version, reference)) problems.push(`${t.path}:${t.line}: julia>=${t.version} is newer than the reference, ${reference}`);
  }
  all.sort((a, b) => (a.version === b.version ? (a.path === b.path ? a.line - b.line : a.path < b.path ? -1 : 1) : newer(a.version, b.version) ? 1 : -1));
  for (const t of all) console.log(`julia>=${t.version}\t${t.path}:${t.line}\t${t.name}`);
  console.log(`${all.length} version tags; the reference is ${reference}`);
  for (const p of problems) console.error(p);
  return problems.length === 0 ? 0 : 1;
}

if (import.meta.main) process.exit(main());
