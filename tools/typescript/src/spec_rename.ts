#!/usr/bin/env bun
/**
 * Rename a spec name or lemma across crates, with the files' imports fixed (#2307).
 *
 * A unification (types' `all_by` is facts' `every`, #1762) is mostly a rename of a spec name in
 * hundreds of places, and the `use` lines that bring it in. This does it by AnTT's rules:
 *
 *     bun tools/typescript/src/spec_rename.ts OLD NEW PATH...                       a rename in place
 *     bun tools/typescript/src/spec_rename.ts OLD NEW --to MODULE PATH...           NEW is MODULE's
 *     bun tools/typescript/src/spec_rename.ts args_by 'every (arg_by $1)' --to M --import every PATH...
 *
 * - **Where:** `.antt` files, whole; `.rt` files only in their spec text: `ghost { … }`, the braces of
 *   `requires`, `ensures`, `invariant`, `decreases`, `total_if` and the like, and comments. A Rattle
 *   item of the same name (`fn all2`) is never touched. A directory is walked for both kinds; any
 *   other file (a README) is skipped.
 * - **Names:** AnTT's, where `-`, `'`, `?` and `!` are part of a name, so `all2` is not in `all2-len`.
 *   A qualified use (`sse.all2`) is renamed too, and loses its qualifier when `--to` moves the name
 *   to another module.
 * - **Imports:** OLD leaves every `use` list, a list over several lines too (with `--to`; without it,
 *   OLD is renamed in the list); a file that then uses NEW gains `from MODULE use NEW` in its header,
 *   `ghost { from MODULE use NEW };` in a `.rt` file, or NEW joins a one-line list from MODULE there.
 * - **One argument:** a NEW with `$1` takes the argument after OLD (a name, or a bracketed term), so
 *   `args_by p xs` becomes `every (arg_by p) xs`. `--import NAME` says what to bring in from `--to`.
 * - **Definitions:** a file that defines OLD (`abbrev pub OLD :`, `pub OLD :`) is an error that names
 *   the line, and nothing is written, unless `--delete-def` deletes the definition, its clauses and
 *   the comment above it.
 *
 * `--dry-run` prints the files it would change, and how many uses in each. (Not `rename_spec.ts`: bun
 * runs any `*_spec.*` file as a test.)
 */
import { readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { join } from "node:path";

// A character of an AnTT name.
const NAME = String.raw`[\p{L}\p{N}_'?!\-]`;
const esc = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

export class RenameError extends Error {}

export interface Options {
  to?: string;
  imports?: string[];
  deleteDef?: boolean;
}

/** The spans of a `.rt` file that hold spec text: ghost lines, contract braces and comments. */
export function specSpans(text: string): [number, number][] {
  const spans: [number, number][] = [];
  const kw = /\b(?:ghost|requires|ensures|invariant|decreases|total_if|panics_only_if|always|variant|assert|proof)\b[^{\n;]*\{/g;
  let m: RegExpExecArray | null;
  while ((m = kw.exec(text))) {
    let depth = 1;
    let i = m.index + m[0].length;
    while (i < text.length && depth > 0) {
      if (text[i] === "{") depth += 1;
      else if (text[i] === "}") depth -= 1;
      i += 1;
    }
    spans.push([m.index, i]);
    kw.lastIndex = i;
  }
  const comment = /\/\/[^\n]*/g;
  while ((m = comment.exec(text))) spans.push([m.index, m.index + m[0].length]);
  return spans.sort((a, b) => a[0] - b[0]);
}

/** The end of the argument that starts at `i` (after spaces): a bracketed term or a name. */
function argEnd(text: string, i: number): number {
  if (text[i] === "(" || text[i] === "[") {
    let depth = 0;
    for (let j = i; j < text.length; j++) {
      if (text[j] === "(" || text[j] === "[") depth += 1;
      else if (text[j] === ")" || text[j] === "]") {
        depth -= 1;
        if (depth === 0) return j + 1;
      }
    }
    throw new RenameError(`an unclosed bracket at offset ${i}`);
  }
  const m = new RegExp(`^(?:${NAME}|\\.)+`, "u").exec(text.slice(i));
  if (!m) throw new RenameError(`no argument at offset ${i}`);
  return i + m[0].length;
}

const isImport = (line: string) => /^\s*(?:ghost \{ )?from \S+ use\b/.test(line);

/** Renames the uses in `seg` (no import lines in it); returns the text and the count. */
function renameUses(seg: string, oldName: string, newName: string, moved: boolean, left: string[]): [string, number] {
  const re = new RegExp(`(?<!${NAME}|\\.)((?:[\\p{L}_][\\p{L}\\p{N}_]*\\.)?)${esc(oldName)}(?!${NAME})`, "gu");
  let out = "";
  let pos = 0;
  let n = 0;
  let m: RegExpExecArray | null;
  while ((m = re.exec(seg))) {
    const qual = m[1] ?? "";
    let end = m.index + m[0].length;
    let repl = newName;
    if (newName.includes("$1")) {
      let a = end;
      while (seg[a] === " ") a += 1;
      let e: number;
      try {
        e = argEnd(seg, a);
      } catch {
        // A use with no argument (prose: `sg.args_by`) is left for a hand edit, and reported.
        left.push(seg.slice(Math.max(0, m.index - 20), end + 20).replace(/\s+/g, " "));
        continue;
      }
      const arg = seg.slice(a, e);
      repl = newName.replace("$1", arg);
      end = e;
    }
    out += seg.slice(pos, m.index) + (moved ? "" : qual) + repl;
    pos = end;
    re.lastIndex = end;
    n += 1;
  }
  return [out + seg.slice(pos), n];
}

/** The line ranges of a file's import blocks: an import line and its indented continuations. */
function importBlocks(lines: string[]): [number, number][] {
  const blocks: [number, number][] = [];
  for (let i = 0; i < lines.length; i++) {
    if (!isImport(lines[i] ?? "")) continue;
    let j = i + 1;
    while (j < lines.length && /^ {4}\S/.test(lines[j] ?? "") && !/[=:→≡]/.test(lines[j] ?? "")) j += 1;
    blocks.push([i, j]);
    i = j - 1;
  }
  return blocks;
}

/** One file's text, renamed; the count of uses; and whether it changed. */
export function renameText(
  text: string,
  rt: boolean,
  oldName: string,
  newName: string,
  opts: Options = {},
  left: string[] = [],
): [string, number] {
  const moved = opts.to !== undefined;
  const lines = text.split("\n");
  // Definitions.
  const defRe = new RegExp(`^(?:abbrev )?pub ${esc(oldName)} :`, "u");
  const defAt = lines.findIndex((l) => defRe.test(l));
  if (defAt >= 0 && !rt) {
    if (!opts.deleteDef) throw new RenameError(`line ${defAt + 1} defines ${oldName}: give --delete-def to delete it`);
    let st = defAt;
    while (st > 0 && (lines[st - 1] ?? "").startsWith("--")) st -= 1;
    let en = defAt + 1;
    const clause = new RegExp(`^${esc(oldName)}(?: |$)`, "u");
    while (en < lines.length && (/^ {2}/.test(lines[en] ?? "") || clause.test(lines[en] ?? ""))) en += 1;
    if (en < lines.length && (lines[en] ?? "").trim() === "") en += 1;
    lines.splice(st, en - st);
  }
  // Imports: drop (or rename) OLD in each list.
  const nameRe = (n: string) => new RegExp(`(?<!${NAME})${esc(n)}(?!${NAME})`, "u");
  for (const [a, b] of importBlocks(lines).reverse()) {
    const block = lines.slice(a, b).join("\n");
    if (!nameRe(oldName).test(block.replace(/^.*? use /, ""))) continue;
    const head = /^(\s*(?:ghost \{ )?from \S+ use )/.exec(block)?.[1] ?? "";
    const tail = rt && /\};?\s*$/.test(block) ? block.match(/\s*\};?\s*$/)?.[0] ?? "" : "";
    const body = block.slice(head.length, block.length - tail.length);
    const items = body.split(",").map((s) => s.trim()).filter((s) => s !== "");
    // The list keeps its layout: the name (and one comma next to it) leaves, or is renamed in place.
    const word = `(?<!${NAME})${esc(oldName)}(?!${NAME})`;
    let newBody = body;
    if (!moved) newBody = body.replace(new RegExp(word, "gu"), newName);
    else if (items.length > 1) {
      const after = new RegExp(`,\\s*${word}`, "u");
      newBody = after.test(body) ? body.replace(after, "") : body.replace(new RegExp(`${word}\\s*,\\s*`, "u"), "");
    }
    const rebuilt = moved && items.length <= 1 ? [] : (head + newBody + tail).split("\n");
    lines.splice(a, b - a, ...rebuilt);
  }
  // Uses, outside the import lines, and in a `.rt` file only in spec text.
  let n = 0;
  const out: string[] = [];
  const blocks = importBlocks(lines);
  const inImport = new Set(blocks.flatMap(([a, b]) => Array.from({ length: b - a }, (_, k) => a + k)));
  let buf: string[] = [];
  const flush = () => {
    if (buf.length === 0) return;
    const seg = buf.join("\n");
    if (rt) {
      let res = "";
      let pos = 0;
      for (const [s, e] of specSpans(seg)) {
        if (s < pos) continue;
        const [r, k] = renameUses(seg.slice(s, e), oldName, newName, moved, left);
        res += seg.slice(pos, s) + r;
        n += k;
        pos = e;
      }
      out.push(res + seg.slice(pos));
    } else {
      const [r, k] = renameUses(seg, oldName, newName, moved, left);
      out.push(r);
      n += k;
    }
    buf = [];
  };
  lines.forEach((l, i) => {
    if (inImport.has(i)) {
      flush();
      out.push(l);
    } else buf.push(l);
  });
  flush();
  let result = out.join("\n");
  // The import of NEW (or the names given) from `--to`.
  if (moved && n > 0) {
    const want = opts.imports ?? (/^[^\s()$]+$/.test(newName) ? [newName] : []);
    const ls = result.split("\n");
    const bl = importBlocks(ls);
    const have = new Set<string>();
    for (const [a, b] of bl) {
      const t = ls.slice(a, b).join(" ");
      if (t.includes(`from ${opts.to} use `)) for (const s of t.replace(/^.*? use /, "").replace(/\};?\s*$/, "").split(",")) have.add(s.trim());
    }
    const need = want.filter((w) => !have.has(w));
    if (need.length > 0) {
      const one = bl.find(([a, b]) => b === a + 1 && (ls[a] ?? "").includes(`from ${opts.to} use `));
      if (one) {
        const [a] = one;
        const l = ls[a] ?? "";
        ls[a] = rt ? l.replace(/\s*\};?\s*$/, `, ${need.join(", ")} };`) : `${l}, ${need.join(", ")}`;
      } else {
        // After the header's last `from … use` or `use … as` line.
        let last = bl.length > 0 ? (bl[bl.length - 1] ?? [0, 0])[1] : 0;
        ls.forEach((l, i) => {
          if (/^\s*(?:ghost \{ )?use \S+ as \S+/.test(l) && i + 1 > last) last = i + 1;
        });
        ls.splice(last, 0, rt ? `ghost { from ${opts.to} use ${need.join(", ")} };` : `from ${opts.to} use ${need.join(", ")}`);
      }
      result = ls.join("\n");
    }
  }
  return [result, n];
}

function files(paths: string[]): string[] {
  const out: string[] = [];
  const walk = (p: string) => {
    const st = statSync(p);
    if (st.isDirectory()) {
      for (const e of readdirSync(p)) if (!e.startsWith(".") && e !== "node_modules") walk(join(p, e));
    } else if (p.endsWith(".antt") || p.endsWith(".rt")) out.push(p);
  };
  paths.forEach(walk);
  return out.sort();
}

export function main(argv: string[]): number {
  const opts: Options = {};
  const pos: string[] = [];
  let dry = false;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (a === "--to") opts.to = argv[++i];
    else if (a === "--import") (opts.imports ??= []).push(argv[++i] ?? "");
    else if (a === "--delete-def") opts.deleteDef = true;
    else if (a === "--dry-run") dry = true;
    else if (a === "-h" || a === "--help") {
      console.log("usage: spec_rename.ts OLD NEW [--to MODULE] [--import NAME]... [--delete-def] [--dry-run] PATH...");
      return 0;
    } else pos.push(a);
  }
  const [oldName, newName, ...paths] = pos;
  if (!oldName || newName === undefined || paths.length === 0) {
    console.error("usage: spec_rename.ts OLD NEW [--to MODULE] [--import NAME]... [--delete-def] [--dry-run] PATH...");
    return 2;
  }
  const edits: [string, string, number][] = [];
  const lefts: string[] = [];
  try {
    for (const f of files(paths)) {
      const text = readFileSync(f, "utf8");
      try {
        const left: string[] = [];
        const [out, n] = renameText(text, f.endsWith(".rt"), oldName, newName, opts, left);
        for (const l of left) lefts.push(`${f}: …${l}…`);
        if (out !== text) edits.push([f, out, n]);
      } catch (e) {
        if (e instanceof RenameError) throw new RenameError(`${f}: ${e.message}`);
        throw e;
      }
    }
  } catch (e) {
    if (e instanceof RenameError) {
      console.error(`error: ${e.message} (nothing written)`);
      return 1;
    }
    throw e;
  }
  for (const [f, out, n] of edits) {
    console.log(`${f}: ${n} use${n === 1 ? "" : "s"}`);
    if (!dry) writeFileSync(f, out);
  }
  if (lefts.length > 0) console.log(`left for a hand edit (no argument to take):\n${lefts.map((l) => "  " + l).join("\n")}`);
  return 0;
}

if (import.meta.main) process.exit(main(process.argv.slice(2)));
