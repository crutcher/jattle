/**
 * Resolving git's diff3 conflict blocks (`merge.conflictstyle=diff3`) line by line, for the merge queue
 * (#1741; the merge coordinator's `merge3_lines.py`, ported). Most batch conflicts are in files where
 * every layer adds or edits a row (`tools/README.md`, a crate's README table, `difftest.py`'s
 * `GENERATORS`), and git gives up on them though the two sides' edits don't overlap.
 *
 * Inside a block, each base line is paired with its counterpart on each side (equal lines first, then
 * by similarity, in order). Then, per base line: changed on one side only, that side's line; changed on
 * both, a word-level three-way merge (`mergeWords`), accepted only when the two edits touch disjoint
 * stretches of the line; deleted on one side and changed on the other, unresolved. Lines a side added
 * stay in place. A block where both sides only added (past the lines all three share at its ends) is
 * `rowmerge.ts`'s `bothAdded` (#1742), the one resolver of that case: ours, then theirs. Without its row
 * files' dedupe, since this resolves code too, where two added functions share lines like `}`.
 *
 * An unresolved block is left as it was, markers and all, so it can't slip through: the caller checks
 * `unresolved`. Never a silent choice: a change on either side is kept or reported.
 */
import { bothAdded } from "../src/rowmerge.ts";

/** Edit operations between two sequences, as difflib's opcodes: `[tag, i1, i2, j1, j2]`. */
export type Op = ["equal" | "replace" | "delete" | "insert", number, number, number, number];

/** The opcodes from `a` to `b`, by a longest common subsequence (equal runs kept whole). */
export function opcodes<T>(a: readonly T[], b: readonly T[]): Op[] {
  const n = a.length, m = b.length;
  // lcs[i][j]: the LCS length of a[i..] and b[j..], in one flat array.
  const w = m + 1;
  const lcs = new Int32Array((n + 1) * w);
  for (let i = n - 1; i >= 0; i--) {
    for (let j = m - 1; j >= 0; j--) {
      lcs[i * w + j] = a[i] === b[j] ? lcs[(i + 1) * w + j + 1]! + 1 : Math.max(lcs[(i + 1) * w + j]!, lcs[i * w + j + 1]!);
    }
  }
  const ops: Op[] = [];
  let i = 0, j = 0, si = 0, sj = 0;
  const flush = () => {
    if (si < i || sj < j) ops.push([si < i && sj < j ? "replace" : si < i ? "delete" : "insert", si, i, sj, j]);
  };
  while (i < n || j < m) {
    if (i < n && j < m && a[i] === b[j]) {
      flush();
      const ei = i, ej = j;
      while (i < n && j < m && a[i] === b[j]) { i++; j++; }
      ops.push(["equal", ei, i, ej, j]);
      si = i; sj = j;
    } else if (j < m && (i === n || lcs[i * w + j + 1]! >= lcs[(i + 1) * w + j]!)) {
      j++;
    } else {
      i++;
    }
  }
  flush();
  return ops;
}

/** Words and the whitespace between them, so that joining them gives the text back. */
export const tokens = (s: string): string[] => s.match(/\s+|\S+/g) ?? [];

/** difflib's ratio on tokens: twice the common tokens over all of them, 1 for two empty lines. */
export function ratio(a: string, b: string): number {
  const ta = tokens(a), tb = tokens(b);
  if (ta.length + tb.length === 0) return 1;
  const common = opcodes(ta, tb).filter(o => o[0] === "equal").reduce((k, o) => k + o[2] - o[1], 0);
  return (2 * common) / (ta.length + tb.length);
}

/**
 * A three-way merge of one line at word level: `ours` and `theirs` each edit `base`; when their edits
 * touch disjoint stretches of it, both apply. An insertion at the same point as the other side's, or at
 * either end of a stretch the other side changed, counts as touching.
 * Null when they overlap.
 */
export function mergeWords(base: string, ours: string, theirs: string): string | null {
  const B = tokens(base), O = tokens(ours), T = tokens(theirs);
  const edits = (X: string[]) => opcodes(B, X).filter(o => o[0] !== "equal").map(([, i1, i2, j1, j2]) => ({ i1, i2, rep: X.slice(j1, j2) }));
  const eo = edits(O), et = edits(T);
  for (const a of eo) {
    for (const b of et) {
      const overlap = Math.max(a.i1, b.i1) < Math.min(a.i2, b.i2) || a.i1 === b.i1
        // an insertion inside or at either end of the other side's edit: whether it goes before or after
        // that edit is a guess
        || (a.i1 === a.i2 && b.i1 <= a.i1 && a.i1 <= b.i2) || (b.i1 === b.i2 && a.i1 <= b.i1 && b.i1 <= a.i2);
      if (overlap) return null;
    }
  }
  const all = [...eo, ...et].sort((x, y) => x.i1 - y.i1 || x.i2 - y.i2);
  const out: string[] = [];
  let i = 0;
  for (const e of all) {
    out.push(...B.slice(i, e.i1), ...e.rep);
    i = e.i2;
  }
  out.push(...B.slice(i));
  return out.join("");
}

/** Base line index to the paired line's index on one side: equal lines, then similar ones in order. */
export function pair(base: readonly string[], side: readonly string[]): Map<number, number> {
  const m = new Map<number, number>();
  for (const [tag, i1, i2, j1, j2] of opcodes(base, side)) {
    if (tag === "equal") {
      for (let k = 0; k < i2 - i1; k++) m.set(i1 + k, j1 + k);
    } else if (tag === "replace") {
      let j = j1;
      for (let i = i1; i < i2; i++) {
        let best = 0, bj = -1;
        for (let jj = j; jj < j2; jj++) {
          const r = ratio(base[i]!, side[jj]!);
          if (r > best) { best = r; bj = jj; }
        }
        if (bj >= 0 && best >= 0.5) { m.set(i, bj); j = bj + 1; }
      }
    }
  }
  return m;
}

/** One block's resolution, with what was done; `text` is null when it stays unresolved. */
export interface Resolution { text: string | null; notes: string[] }

/** Resolve one block from its three sides, each a list of lines with their newlines. */
export function resolveBlock(ours: string[], base: string[], theirs: string[]): Resolution {
  const notes: string[] = [];
  const strip = (ls: string[]) => ls.map(l => l.replace(/\n$/, ""));
  const added = bothAdded({ ours: strip(ours), base: strip(base), theirs: strip(theirs) }, false);
  if (added !== null) return { text: added.map(l => l + "\n").join(""), notes: ["both added (rowmerge)"] };
  const mo = pair(base, ours), mt = pair(base, theirs);
  // Names with a digit that one side took out of the whole block, such as a renumbering's `d-eq108` to
  // `d-eq110` (B42: #2140 renumbered, #1723 had added a term to one of those lines with the old number,
  // and the word merge kept it, which Rattle then refused). A merged line still holding one is left.
  const numbered = (ls: string[]) => new Set(ls.join("").match(/[A-Za-z_]*\d[A-Za-z0-9_]*/g) ?? []);
  const nb = numbered(base), no = numbered(ours), nt = numbered(theirs);
  const gone = new Set([...nb].filter(x => !nt.has(x) || !no.has(x)));
  const invO = new Map([...mo].map(([k, v]) => [v, k])), invT = new Map([...mt].map(([k, v]) => [v, k]));
  const res = new Map<number, string | null>();
  let ok = true;
  base.forEach((b, i) => {
    const o = mo.has(i) ? ours[mo.get(i)!]! : null, t = mt.has(i) ? theirs[mt.get(i)!]! : null;
    if (o === b) res.set(i, t);
    else if (t === b) res.set(i, o);
    else if (o === t) res.set(i, o);
    else if (o === null || t === null) { ok = false; notes.push(`deleted on one side, changed on the other: ${b.slice(0, 40)}`); }
    else {
      const w = mergeWords(b, o, t);
      if (w === null) { ok = false; notes.push(`both changed, overlapping: ${b.slice(0, 40)}`); }
      else {
        const stale = [...numbered([w])].filter(x => gone.has(x));
        if (stale.length > 0) { ok = false; notes.push(`word-merged, but keeps ${stale.map(x => `\`${x}\``).join(", ")}, which one side renamed away: ${b.slice(0, 40)}`); }
        else { res.set(i, w); notes.push(`word-merged: ${b.slice(0, 40)}`); }
      }
    }
  });
  if (!ok) return { text: null, notes };
  // theirs' additions, keyed by the base line they follow (-1: the start)
  const tadd = new Map<number, string[]>();
  let prev = -1;
  theirs.forEach((l, j) => {
    if (invT.has(j)) prev = invT.get(j)!;
    else tadd.set(prev, [...(tadd.get(prev) ?? []), l]);
  });
  const out = [...(tadd.get(-1) ?? [])];
  ours.forEach((l, j) => {
    if (invO.has(j)) {
      const i = invO.get(j)!;
      const r = res.get(i);
      if (r !== null && r !== undefined) out.push(r);
      out.push(...(tadd.get(i) ?? []));
    } else out.push(l);
  });
  base.forEach((_, i) => { if (!mo.has(i)) out.push(...(tadd.get(i) ?? [])); });
  return { text: out.join(""), notes };
}

const BLOCK = /^<<<<<<< [^\n]*\n([\s\S]*?)^\|\|\|\|\|\|\| [^\n]*\n([\s\S]*?)^=======\n([\s\S]*?)^>>>>>>> [^\n]*\n/gm;

/** Lines with their newlines kept. */
const lines = (s: string): string[] => s.match(/[^\n]*\n|[^\n]+$/g) ?? [];

/** Resolve every diff3 block in a file's text; `unresolved` counts the blocks left in place. */
export function resolveText(text: string): { text: string; unresolved: number; notes: string[] } {
  let unresolved = 0;
  const notes: string[] = [];
  const out = text.replace(BLOCK, (whole, o: string, b: string, t: string) => {
    const r = resolveBlock(lines(o), lines(b), lines(t));
    notes.push(...r.notes);
    if (r.text === null) { unresolved++; return whole; }
    return r.text;
  });
  return { text: out, unresolved, notes };
}

/** Whether a text still holds a conflict marker line. */
export const hasMarkers = (text: string): boolean => /^(<<<<<<< |\|\|\|\|\|\|\| |>>>>>>> )/m.test(text);
