/**
 * Writes the syntax crate's `specs/Classes.antt`: the classes of token kinds that Julia's parser tests,
 * taken from JuliaSyntax itself under the reference Julia (`tools/reference_julia`; ported from
 * `tools/python/classes.py`, #829). With it, `src/classes.rt` (the same in Rattle, proved equal to it)
 * and `lemmas/Classes.antt` (each class as a membership of the kind's number).
 *
 * JuliaSyntax has one kind for each operator outside ASCII, and tests a kind's class by where it falls
 * in its list of kinds. Verne has one kind, `UnicodeOperator`, with the character as payload, so a class
 * is a list of Verne's kinds and a list of ranges of code points.
 *
 *     bun tools/typescript/src/classes.ts      (with the reference Julia on the path, or JULIA set)
 */
import { spawnSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { crateDir } from "../lib/crate_dirs.ts";
import { isAlnumChar, juliaName, juliaText } from "../lib/julia_names.ts";
import { writeErr } from "../lib/output.ts";
import { juliaCommand, rattleEnum, rattleVariants, referenceJulia } from "../lib/toolkit.ts";

const GEN = "tools/typescript/src/classes.ts";

export const GROUPS = ["assignment", "pair", "conditional", "arrow", "lazy_or", "lazy_and", "comparison", "pipe_lt", "pipe_gt",
  "colon", "plus", "bitshift", "times", "rational", "power", "decl", "where", "dot", "quote", "compound_assign"];
export const CLASSES = ["keyword", "contextual_keyword", "block_continuation_keyword", "literal", "number", "operator", "error",
  "takes_suffix_flag"];

// Julia 1.14 keeps a precedence on each operator token, not on its kind: most operators are the one kind
// `Operator`, and `is_prec_*` reads the token's numeric flags. So each of Verne's operator kinds is asked
// about as a token of its own text, after `x `, as the parse stream holds it; and its suffixed form too,
// whose precedence has to be the same (Verne's parser gives a suffixed operator its kind's precedence).
// Other kinds are asked about by name. Then each operator outside ASCII that 1.14 knows, as `U+n`.
export const DUMP = [
  "",
  "const JS = Base.JuliaSyntax",
  "const T = JS.Tokenize",
  "REFERENCE = VersionNumber(ARGS[3])",
  "VERSION == REFERENCE || error(\"the reference is Julia $REFERENCE, and this is $VERSION\")",
  "groups = Symbol.(split(ARGS[1], \",\"))",
  "classes = Symbol.(split(ARGS[2], \",\"))",
  "as_token(k, f) = JS.SyntaxToken(JS.SyntaxHead(k, f), k, false, UInt32(0))",
  "# The token of `text` after `x` (and a space, unless it's the adjoint), or nothing if it isn't one.",
  "function token_of(text)",
  "    before = text == \"'\" || startswith(text, \"'\") ? \"x\" : \"x \"",
  "    ts = [t for t in T.tokenize(before * text)]",
  "    length(ts) == (before == \"x\" ? 3 : 4) || return nothing",
  "    t = ts[end - 1]",
  "    t.endbyte - t.startbyte + 1 == sizeof(text) || return nothing",
  "    k = T.kind(t)",
  "    f = JS.EMPTY_FLAGS",
  "    if (k == JS.K\"Operator\" || t.op_precedence == T.PREC_COMPOUND_ASSIGN) && t.op_precedence != T.PREC_NONE",
  "        f |= JS.set_numeric_flags(Int(t.op_precedence))",
  "    end",
  "    as_token(k, f)",
  "end",
  "prec_of(t) = join([x for x in groups if getfield(JS, Symbol(\"is_prec_\", x))(t)], \",\")",
  "function show_kind(name, text, jname)",
  "    t = isempty(text) ? nothing : token_of(text)",
  "    if t === nothing",
  "        k = try JS.Kind(jname) catch; return end",
  "        t = as_token(k, JS.EMPTY_FLAGS)",
  "        suf = \"-\"",
  "    else",
  "        k = JS.kind(t)",
  "        ts = token_of(text * \"₁\")",
  "        suf = ts === nothing ? \"-\" : prec_of(ts)",
  "    end",
  "    c = [x for x in classes if x == :takes_suffix_flag ? suf != \"-\" : getfield(JS, Symbol(\"is_\", x))(k)]",
  "    println(name, \"\\t\", prec_of(t), \"\\t\", join(c, \",\"), \"\\t\", suf, \"\\t\", repr(string(JS.untokenize(k))))",
  "end",
  "for line in eachline(stdin)",
  "    name, text, jname = split(line, \"\\t\")",
  "    show_kind(name, text, jname)",
  "end",
  "points = Set{Char}()",
  "for (_, cs) in JS.generic_operators_by_level",
  "    union!(points, cs)",
  "end",
  "for (_, name) in JS._kind_int_to_str",
  "    length(name) == 1 && !isascii(name[1]) && push!(points, name[1])",
  "end",
  "for c in sort(collect(points))",
  "    show_kind(\"U+$(Int(c))\", string(c), \"\")",
  "end",
  "",
].join("\n");

/** A text as an AnTT quoted text, whose escapes are Rust's. */
export const anttString = (text: string) => '"' + text.replaceAll("\\", "\\\\").replaceAll('"', '\\"') + '"';

/**
 * A string literal as Julia's `repr` writes it, read back as Python's `ast.literal_eval` reads it (after
 * `\$` becomes `$`): the escapes Python knows are decoded, and a backslash before any other character
 * stays.
 */
export function juliaString(lit: string): string {
  const s = lit.replaceAll("\\$", "$");
  const q = s[0];
  if ((q !== '"' && q !== "'") || s.length < 2 || s.at(-1) !== q) throw new Error(`not a string literal: ${lit}`);
  const body = s.slice(1, -1);
  const simple: Record<string, string> = { "\\": "\\", "'": "'", '"': '"', a: "\x07", b: "\b", f: "\f", n: "\n", r: "\r", t: "\t", v: "\v", "\n": "" };
  let out = "";
  for (let i = 0; i < body.length; i++) {
    const c = body[i] ?? "";
    if (c !== "\\") {
      out += c;
      continue;
    }
    const d = body[i + 1] ?? "";
    if (Object.hasOwn(simple, d)) {
      out += simple[d];
      i += 1;
    } else if (/[0-7]/.test(d)) {
      const m = /^[0-7]{1,3}/.exec(body.slice(i + 1))?.[0] ?? d;
      out += String.fromCodePoint(Number.parseInt(m, 8));
      i += m.length;
    } else if (d === "x" || d === "u" || d === "U") {
      const n = d === "x" ? 2 : d === "u" ? 4 : 8;
      const hex = body.slice(i + 2, i + 2 + n);
      if (!new RegExp(`^[0-9a-fA-F]{${n}}$`).test(hex)) throw new Error(`a bad \\${d} escape in ${lit}`);
      out += String.fromCodePoint(Number.parseInt(hex, 16));
      i += 1 + n;
    } else {
      out += c;
    }
  }
  return out;
}

/** Python's `str.isalnum`: not empty, and every character a letter or a number. */
const isAlnum = (s: string) => s.length > 0 && [...s].every(isAlnumChar);
const utf8 = (s: string) => new TextEncoder().encode(s);

/** The ranges `[first, last]` of a list of code points, sorted. */
export function ranges(ps: number[]): [number, number][] {
  const found: [number, number][] = [];
  for (const p of [...ps].sort((a, b) => a - b)) {
    const last = found.at(-1);
    if (last && last[1] === p - 1) last[1] = p;
    else found.push([p, p]);
  }
  return found;
}

/** A group's name as a constructor: `lazy_or` → `LazyOr`. */
export const cname = (g: string) =>
  g
    .split("_")
    .map((w) => (w ? (w[0] ?? "").toUpperCase() + w.slice(1).toLowerCase() : ""))
    .join("");

/** Python's `repr` of a dict of numbers, or of pairs of numbers. */
const pyDict = (entries: [string, number | [number, number]][]) =>
  `{${entries.map(([k, v]) => `'${k}': ${typeof v === "number" ? v : `(${v[0]}, ${v[1]})`}`).join(", ")}}`;

export type Found = [string, string][];

/** What the dumper takes on standard input: each kind by its text if that isn't a word, and else by its name. */
export function feed(found: Found): string {
  const kinds = found.map(([k]) => k).filter((k) => k !== "UnicodeOperator");
  // CompoundOp is 1.14's `Operator` as a compound assignment's, which only the lexer's context makes.
  const lines = kinds.map((k) => {
    let text = juliaText(k);
    if (k === "CompoundOp" || !text || isAlnumChar([...text][0] ?? "")) text = "";
    return `${k}\t${text}\t${juliaName(k)}`;
  });
  return lines.join("\n") + "\n";
}

/** The three files' texts, by path relative to the syntax crate, and what the tool prints, from the dumper's output. */
export function generate(found: Found, heads: string[], out: string, reference: string): { files: Map<string, string>; printed: string } {
  const allKinds = found.map(([k]) => k);
  const kindPatterns = found.map(([k, payload]) => (payload ? `(${k} p)` : k));
  const kinds = allKinds.filter((k) => k !== "UnicodeOperator");

  const texts = new Map<string, string>(); // our kind -> untokenize(kind)
  const prec = new Map<string, string>(); // our kind -> group
  const precPoints = new Map<string, number[]>(GROUPS.map((g) => [g, []]));
  const members = new Map<string, string[]>(CLASSES.map((c) => [c, []]));
  const points = new Map<string, number[]>(CLASSES.map((c) => [c, []]));
  const get = <T>(m: Map<string, T[]>, k: string): T[] => {
    const v = m.get(k);
    if (v === undefined) throw new Error(`KeyError: '${k}'`);
    return v;
  };
  for (const line of out.split("\n")) {
    if (!line) continue;
    const cells = line.split("\t");
    if (cells.length !== 5) throw new Error(`a line of ${cells.length} fields, not 5: ${line}`);
    let [name = "", groupsCell = "", classesCell = "", suffixed = "", text = ""] = cells;
    if (name === "CompoundOp") groupsCell = "compound_assign";
    const groups = groupsCell ? groupsCell.split(",") : [];
    const classes = classesCell ? classesCell.split(",") : [];
    if (groups.length > 1) throw new Error(line);
    if (suffixed !== "-") {
      const same = suffixed.split(",").join("\0") === groups.join("\0");
      if (!(same || (!suffixed && groups.length === 0))) throw new Error(`a suffix changes the precedence: ${line}`);
    }
    if (name.startsWith("U+")) {
      const p = Number.parseInt(name.slice(2), 10);
      for (const g of groups) get(precPoints, g).push(p);
      for (const c of classes) get(points, c).push(p);
    } else {
      texts.set(name, juliaString(text));
      if (groups.length) prec.set(name, groups[0] ?? "");
      for (const c of classes) get(members, c).push(name);
    }
  }
  const pp = (g: string) => get(precPoints, g);
  const pts = (c: string) => get(points, c);
  const mem = (c: string) => get(members, c);

  let lines = [
    `-- The classes of token kinds that Julia's parser tests. Generated by ${GEN} from`,
    `-- JuliaSyntax under Julia ${reference}: don't edit it by hand.`,
    "--",
    "-- A class is a list of kinds, and for `UnicodeOperator`, ranges of code points: each range is",
    "-- its first and last code point.",
    "from Prim.Native.Nat use ℕ, ◌%◌, ◌+◌, ◌/◌",
    "from Rattle.lexer.specs.Unicode use in_ranges",
    "from Rattle.lexer.types use token-Kind as Kind, UnicodeOperator",
    "from Rattle.syntax.types use classes-Prec as Prec",
    "from Rattle.syntax.types use",
    "    " + [...GROUPS.filter((g) => pp(g).length).map((g) => `classes-PREC_${g.toUpperCase()}`), ...CLASSES.filter((c) => pts(c).length).map((c) => `classes-${c.toUpperCase()}_POINTS`)].join(", "),
    "from Rattle.syntax.types use",
    "    " + ["NoPrec", ...GROUPS.map(cname)].join(", "),
    "from Rattle.lexer.types use",
    "    " + kinds.join(", "),
    "from Rattle.lexer.specs.Kinds use code, point",
    "from Rattle.syntax.types use tree-Head as Head, Token as HeadToken",
    "from Rattle.syntax.types use",
    "    " + heads.filter((h) => h !== "Token").join(", "),
    "from text.TextBytes use bytes",
    "from native.Bool use eqb, ltb",
    "from std.Bool use ◌&&◌",
    "from std.Bool use Bool, false, true",
    "from std.List use List, [], ◌∷◌",
    "",
  ];
  lines.push(
    "-- The UTF-8 encoding of a code point. Past U+1FFFFF, which no character is, the first byte keeps",
    "-- only the bits that fit, so that every byte is below 256.",
    "abbrev pub utf8 : ℕ → List ℕ",
    "utf8 p = cond (ltb p 128) [ p ] (cond (ltb p 2048) [ 192 + p / 64, 128 + p % 64 ]",
    "    (cond (ltb p 65536) [ 224 + p / 4096, 128 + p / 64 % 64, 128 + p % 64 ]",
    "      [ 240 + p / 262144 % 8, 128 + p / 4096 % 64, 128 + p / 64 % 64, 128 + p % 64 ]))",
    "",
  );
  lines.push("-- The precedence of an operator outside ASCII.", "abbrev pub prec_of_point : ℕ → Prec", "prec_of_point p =");
  let expr = "NoPrec";
  for (const g of [...GROUPS].reverse()) {
    if (pp(g).length) expr = `cond (in_ranges p classes-PREC_${g.toUpperCase()}) ${cname(g)} (${expr})`;
  }
  lines.push("    " + expr, "", "-- The precedence of a kind, as JuliaSyntax's `is_prec_*` tests give it.", "unfoldable pub prec : Kind → Prec");
  for (const k of kinds) {
    const g = prec.get(k);
    if (g !== undefined) lines.push(`prec ${k} = ${cname(g)}`);
  }
  lines.push("prec (UnicodeOperator p) = prec_of_point p", "prec other = NoPrec", "");
  for (const c of CLASSES) {
    const rs = ranges(pts(c));
    const doc = c === "takes_suffix_flag" ? "the lexer's `optakessuffix`: whether a suffix sets the flag" : `\`is_${c}\``;
    lines.push(`-- JuliaSyntax's ${doc}.`, `unfoldable pub is_${c} : Kind → Bool`);
    for (const k of kinds) if (mem(c).includes(k)) lines.push(`is_${c} ${k} = true`);
    if (rs.length) lines.push(`is_${c} (UnicodeOperator p) = in_ranges p classes-${c.toUpperCase()}_POINTS`);
    lines.push(`is_${c} other = false`, "");
  }
  // The length of an operator's own text, before any suffix.
  lines.push("-- The length in bytes of an operator's own text, before any suffix such as `₁`.", "abbrev pub op_length : Kind → ℕ");
  for (const k of kinds) {
    const name = juliaText(k);
    if (mem("operator").includes(k) && k !== "CompoundOp" && !isAlnum(name)) lines.push(`op_length ${k} = ${utf8(name).length}`);
  }
  lines.push("op_length (UnicodeOperator p) = cond (ltb p 128) 1 (cond (ltb p 2048) 2 (cond (ltb p 65536) 3 4))", "op_length other = 0", "");
  // The text of each kind, as JuliaSyntax's `untokenize` gives it, for messages.
  lines.push("-- The text of a kind, as JuliaSyntax's `untokenize` gives it, for messages.", "abbrev pub kind_text : Kind → List ℕ");
  for (const k of kinds) {
    const t = texts.get(k);
    if (t !== undefined) lines.push(`kind_text ${k} = bytes ${anttString(t)}`);
  }
  lines.push("kind_text (UnicodeOperator p) = utf8 p", "kind_text other = []", "");
  // Precedences: a number for each, to compare them.
  const precs = ["NoPrec", ...GROUPS.map(cname)];
  lines.push("-- Whether two precedences are the same.", "abbrev pub prec_code : Prec → ℕ");
  lines.push(...precs.map((q, i) => `prec_code ${q} = ${i}`));
  lines.push("", "abbrev pub same_prec : Prec → Prec → Bool", "same_prec a b = eqb (prec_code a) (prec_code b)", "");
  // Heads: a number for each, to compare them.
  lines.push("-- A number for each head, to compare them: a token's kind has its code, and the others count", "-- from 1000.", "abbrev pub head_code : Head → ℕ", "head_code (HeadToken k) = code k");
  heads.forEach((h, i) => {
    if (h !== "Token") lines.push(`head_code ${h} = ${1000 + i}`);
  });
  lines.push(
    "",
    "-- Whether two heads are the same.",
    "abbrev pub same_head : Head → Head → Bool",
    "same_head (HeadToken a) (HeadToken b) = eqb (code a) (code b) && eqb (point a) (point b)",
    "same_head a b = eqb (head_code a) (head_code b)",
    "",
  );
  const specText = lines.join("\n").split("from std.Bool use Bool, false, true").join("from std.Bool use Bool, cond, false, true");
  lines = [];

  const codeOf = new Map(allKinds.map((k, i) => [k, i]));
  const uop = codeOf.get("UnicodeOperator");
  const table = (name: string, rs: [number, number][], doc: string) => {
    const flat = rs.flatMap(([a, b]) => [String(a), String(b)]);
    const rows: string[] = [];
    for (let i = 0; i < flat.length; i += 12) rows.push(flat.slice(i, i + 12).join(", ") + ",");
    return [`/// ${doc}`, `pub const ${name}: [u32; ${flat.length}] = [`, ...rows.map((r) => "    " + r), "];", ""];
  };
  const codes = (ks: string[]) =>
    ks
      .map((k) => {
        const n = codeOf.get(k);
        if (n === undefined) throw new Error(`KeyError: '${k}'`);
        return String(n);
      })
      .join(", ");
  const rt = [
    `//! Classes of token kinds that Julia's parser tests. Generated by ${GEN} from JuliaSyntax under`,
    `//! Julia ${reference}: don't edit it by hand. A class is a list of kinds, and for \`UnicodeOperator\`, a`,
    "//! table of ranges of code points, as the first and last code point of each.",
    "",
    "use lexer::token::Kind;",
    "use lexer::kinds::{code, member, point};",
    "use lexer::unicode::in_ranges;",
    "",
    "ghost { use Rattle.syntax.specs.Classes as spec };",
    "",
    "/// The precedence of an operator, from loosest to tightest, as JuliaSyntax groups them.",
    "#[derive(Clone, Copy)]",
    "pub enum Prec {",
    "    /// Not a binary operator",
    "    NoPrec,",
  ];
  rt.push(...precs.filter((q) => q !== "NoPrec").map((q) => `    ${q},`), "}", "");
  for (const g of GROUPS) if (pp(g).length) rt.push(...table(`PREC_${g.toUpperCase()}`, ranges(pp(g)), `Operators outside ASCII of precedence \`${cname(g)}\`.`));
  for (const c of CLASSES) if (pts(c).length) rt.push(...table(`${c.toUpperCase()}_POINTS`, ranges(pts(c)), `Operators outside ASCII in \`is_${c}\`.`));
  rt.push("/// The precedence of an operator outside ASCII.", "pub fn prec_of_point(p: u32) -> Prec", "    ensures { result ≡ spec.prec_of_point p }", "{");
  for (const g of GROUPS) if (pp(g).length) rt.push(`    if in_ranges(p, &PREC_${g.toUpperCase()}) {`, `        return Prec::${cname(g)};`, "    }");
  rt.push(
    "    Prec::NoPrec",
    "}",
    "",
    "/// The precedence of a kind, as JuliaSyntax's `is_prec_*` tests give it.",
    "pub fn prec(kind: Kind) -> Prec",
    "    ensures { result ≡ spec.prec kind }",
    "{",
    "    let c = code(kind);",
    `    if c == ${uop} {`,
    "        return prec_of_point(point(kind));",
    "    }",
  );
  let precLemma = "NoPrec";
  for (const g of [...GROUPS].reverse()) {
    const ks = kinds.filter((k) => prec.get(k) === g);
    if (ks.length) precLemma = `cond (member (code k) [ ${codes(ks)} ]) ${cname(g)} (${precLemma})`;
  }
  for (const g of GROUPS) {
    const ks = kinds.filter((k) => prec.get(k) === g);
    if (ks.length) rt.push(`    if member(c, &[${codes(ks)}]) {`, `        return Prec::${cname(g)};`, "    }");
  }
  rt.push("    Prec::NoPrec", "}", "");
  const lem = [
    `-- Each class of kinds is a membership of the kind's number. Generated by ${GEN}: don't`,
    "-- edit it by hand.",
    "from Rattle.lexer.specs.Kinds use code, member, point",
    "from Rattle.syntax.specs.Classes use prec, prec_of_point, " + CLASSES.map((c) => `is_${c}`).join(", "),
    "from Rattle.lexer.specs.Unicode use in_ranges",
    "from Rattle.lexer.types use token-Kind as Kind",
    "from Rattle.syntax.types use classes-Prec as Prec",
    "from Rattle.syntax.types use",
    "    " + precs.join(", "),
    "from Rattle.syntax.types use",
    "    " + CLASSES.filter((c) => pts(c).length).map((c) => `classes-${c.toUpperCase()}_POINTS`).join(", "),
    "from Rattle.lexer.types use",
    "    " + allKinds.join(", "),
    "from std.Bool use cond, false",
    "from std.List use [], ◌∷◌",
    "from std.Path use refl, ◌≡◌",
    "",
    `pub prec-code : (k : Kind) → prec k ≡ cond (member (code k) [ ${uop} ]) (prec_of_point (point k)) (${precLemma})`,
    "unfolding prec",
  ];
  lem.push(...kindPatterns.map((pat) => `prec-code ${pat} = refl`), "");
  for (const c of CLASSES) {
    const ks = kinds.filter((k) => mem(c).includes(k));
    let rhs = ks.length ? `member (code k) [ ${codes(ks)} ]` : "false";
    if (pts(c).length) rhs = `cond (member (code k) [ ${uop} ]) (in_ranges (point k) classes-${c.toUpperCase()}_POINTS) (${rhs})`;
    lem.push(`pub is_${c}-code : (k : Kind) → is_${c} k ≡ ${rhs}`, `unfolding is_${c}`);
    lem.push(...kindPatterns.map((pat) => `is_${c}-code ${pat} = refl`), "");
    rt.push(`/// JuliaSyntax's \`is_${c}\`.`, `pub fn is_${c}(kind: Kind) -> bool`, `    ensures { result ≡ spec.is_${c} kind }`, "{");
    if (pts(c).length) {
      rt.push("    let c = code(kind);", `    if c == ${uop} {`, `        return in_ranges(point(kind), &${c.toUpperCase()}_POINTS);`, "    }");
      rt.push(ks.length ? `    member(c, &[${codes(ks)}])` : "    false");
    } else {
      rt.push(ks.length ? `    member(code(kind), &[${codes(ks)}])` : "    false");
    }
    rt.push("}", "");
  }
  rt.push(
    "/// A message's bytes, from a literal.", "pub fn bytes_of(text: &[u8]) -> Vec<u8>", "    ensures { result ≡ text.now }", "{",
    "    let mut out = Vec::new();", "    let mut i = 0;", "    while i < text.len() {", "        out.push(text[i]);",
    "        i += 1;", "    }", "    out", "}", "",
    "/// Two messages, one after the other.", "pub fn join(a: Vec<u8>, b: Vec<u8>) -> Vec<u8>", "    ensures { result ≡ a ++ b }", "{",
    "    let mut out = a;", "    let mut i = 0;", "    while i < b.len() {", "        out.push(b[i]);", "        i += 1;", "    }", "    out", "}", "",
    "/// The UTF-8 encoding of a code point.", "pub fn utf8_of(p: u32) -> Vec<u8>", "    ensures { result ≡ spec.utf8 p }", "{",
    "    let mut out = Vec::new();",
    "    if p < 128 {", "        out.push(p as u8);",
    "    } else if p < 2048 {", "        out.push((192 + p / 64) as u8);", "        out.push((128 + p % 64) as u8);",
    "    } else if p < 65536 {", "        out.push((224 + p / 4096) as u8);", "        out.push((128 + p / 64 % 64) as u8);", "        out.push((128 + p % 64) as u8);",
    "    } else {", "        out.push((240 + p / 262144 % 8) as u8);", "        out.push((128 + p / 4096 % 64) as u8);", "        out.push((128 + p / 64 % 64) as u8);", "        out.push((128 + p % 64) as u8);",
    "    }", "    out", "}", "",
    "/// The text of a kind, as JuliaSyntax's `untokenize` gives it, for messages.", "pub fn kind_text(kind: Kind) -> Vec<u8>",
    "    ensures { result ≡ spec.kind_text kind }", "{", "    match kind {",
  );
  for (const k of allKinds) {
    const t = texts.get(k);
    if (k === "UnicodeOperator") rt.push("        Kind::UnicodeOperator(p) => utf8_of(p),");
    else if (t !== undefined) rt.push(`        Kind::${k} => bytes_of(&[${[...utf8(t)].join(", ")}]),`);
    else rt.push(`        Kind::${k} => Vec::new(),`);
  }
  rt.push("    }", "}", "");
  const printed =
    pyDict(GROUPS.map((g) => [g, pp(g).length])) + " " + pyDict(CLASSES.map((c): [string, [number, number]] => [c, [mem(c).length, pts(c).length]]));
  return {
    files: new Map([
      ["specs/Classes.antt", specText],
      ["src/classes.rt", rt.join("\n")],
      ["lemmas/Classes.antt", lem.join("\n")],
    ]),
    printed,
  };
}

export function main(): number {
  const reference = referenceJulia();
  const found = rattleEnum(join(crateDir("lexer"), "src/token.rt"), "Kind");
  const heads = rattleVariants(join(crateDir("syntax"), "src/tree.rt"), "Head");
  const [cmd = "", ...args] = juliaCommand("-e", DUMP, GROUPS.join(","), CLASSES.join(","), reference);
  const run = spawnSync(cmd, args, { input: feed(found), encoding: "utf8", maxBuffer: 1 << 30 });
  if (run.error !== undefined || run.status !== 0) {
    writeErr(run.stderr || `error: ${run.error?.message ?? `julia exited ${run.status}`}\n`);
    return 1;
  }
  const { files, printed } = generate(found, heads, run.stdout.replace(/\r\n?/g, "\n"), reference);
  const syntax = crateDir("syntax");
  for (const [rel, text] of files) writeFileSync(join(syntax, rel), text);
  console.log(printed);
  return 0;
}

if (import.meta.main) process.exit(main());
