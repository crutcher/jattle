#!/usr/bin/env python3
"""Writes crates/syntax/specs/Classes.antt: the classes of token kinds that Julia's parser tests,
taken from JuliaSyntax itself under the reference Julia (tools/reference_julia).

JuliaSyntax has one kind for each operator outside ASCII, and tests a kind's class by where it falls
in its list of kinds. Jattle has one kind, `UnicodeOperator`, with the character as payload, so a
class is a list of Jattle's kinds and a list of ranges of code points.

  tools/classes.py      (with the reference Julia on the path)
"""
import pathlib, re, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REFERENCE = (ROOT / "tools" / "reference_julia").read_text().strip()
sys.path.insert(0, str(ROOT / "tests" / "conformance" / "lexer"))
from julia_names import julia_name, julia_text

GROUPS = ["assignment", "pair", "conditional", "arrow", "lazy_or", "lazy_and", "comparison", "pipe_lt", "pipe_gt",
          "colon", "plus", "bitshift", "times", "rational", "power", "decl", "where", "dot", "quote", "compound_assign"]
CLASSES = ["keyword", "contextual_keyword", "block_continuation_keyword", "literal", "number", "operator", "error",
           "takes_suffix_flag"]

# Julia 1.14 keeps a precedence on each operator token, not on its kind: most operators are the one kind
# `Operator`, and `is_prec_*` reads the token's numeric flags. So each of Jattle's operator kinds is asked
# about as a token of its own text, after `x `, as the parse stream holds it; and its suffixed form too,
# whose precedence has to be the same (Jattle's parser gives a suffixed operator its kind's precedence).
# Other kinds are asked about by name. Then each operator outside ASCII that 1.14 knows, as `U+n`.
DUMP = r"""
const JS = Base.JuliaSyntax
const T = JS.Tokenize
REFERENCE = VersionNumber(ARGS[3])
VERSION == REFERENCE || error("the reference is Julia $REFERENCE, and this is $VERSION")
groups = Symbol.(split(ARGS[1], ","))
classes = Symbol.(split(ARGS[2], ","))
as_token(k, f) = JS.SyntaxToken(JS.SyntaxHead(k, f), k, false, UInt32(0))
# The token of `text` after `x` (and a space, unless it's the adjoint), or nothing if it isn't one.
function token_of(text)
    before = text == "'" || startswith(text, "'") ? "x" : "x "
    ts = [t for t in T.tokenize(before * text)]
    length(ts) == (before == "x" ? 3 : 4) || return nothing
    t = ts[end - 1]
    t.endbyte - t.startbyte + 1 == sizeof(text) || return nothing
    k = T.kind(t)
    f = JS.EMPTY_FLAGS
    if (k == JS.K"Operator" || t.op_precedence == T.PREC_COMPOUND_ASSIGN) && t.op_precedence != T.PREC_NONE
        f |= JS.set_numeric_flags(Int(t.op_precedence))
    end
    as_token(k, f)
end
prec_of(t) = join([x for x in groups if getfield(JS, Symbol("is_prec_", x))(t)], ",")
function show_kind(name, text, jname)
    t = isempty(text) ? nothing : token_of(text)
    if t === nothing
        k = try JS.Kind(jname) catch; return end
        t = as_token(k, JS.EMPTY_FLAGS)
        suf = "-"
    else
        k = JS.kind(t)
        ts = token_of(text * "₁")
        suf = ts === nothing ? "-" : prec_of(ts)
    end
    c = [x for x in classes if x == :takes_suffix_flag ? suf != "-" : getfield(JS, Symbol("is_", x))(k)]
    println(name, "\t", prec_of(t), "\t", join(c, ","), "\t", suf, "\t", repr(string(JS.untokenize(k))))
end
for line in eachline(stdin)
    name, text, jname = split(line, "\t")
    show_kind(name, text, jname)
end
points = Set{Char}()
for (_, cs) in JS.generic_operators_by_level
    union!(points, cs)
end
for (_, name) in JS._kind_int_to_str
    length(name) == 1 && !isascii(name[1]) && push!(points, name[1])
end
for c in sort(collect(points))
    show_kind("U+$(Int(c))", string(c), "")
end
"""

def variants_of(path, enum):
    body = re.search(rf"pub enum {enum} \{{(.*?)^\}}", path.read_text(), re.S | re.M).group(1)
    return re.findall(r"^\s*(\w+)(?:\(\w+\))?,", body, re.M)

def antt_string(text):
    """A text as an AnTT quoted text, whose escapes are Rust's."""
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'

def julia_string(lit):
    """A string literal as Julia's repr writes it, read back."""
    import ast
    return ast.literal_eval(lit.replace("\\$", "$"))

def main():
    body = re.search(r"pub enum Kind \{(.*?)^\}", (ROOT / "crates/lexer/src/token.rt").read_text(), re.S | re.M).group(1)
    found = re.findall(r"^\s*(\w+)(\(\w+\))?,", body, re.M)
    all_kinds = [k for k, _ in found]
    all_kinds_ctors = all_kinds
    kind_patterns = [f"({k} p)" if payload else k for k, payload in found]
    kinds = [k for k in all_kinds if k != "UnicodeOperator"]

    # Each kind as the dumper takes it: by its text if that isn't a word, and otherwise by its name.
    # CompoundOp is 1.14's `Operator` as a compound assignment's, which only the lexer's context makes.
    feed = []
    for k in kinds:
        text = julia_text(k)
        if k == "CompoundOp" or not text or text[0].isalnum():
            text = ""
        feed.append(f"{k}\t{text}\t{julia_name(k)}")
    stdin = "\n".join(feed) + "\n"
    out = subprocess.run(["julia", "--startup-file=no", "-e", DUMP, ",".join(GROUPS), ",".join(CLASSES), REFERENCE],
                         input=stdin, capture_output=True, text=True)
    if out.returncode:
        sys.exit(out.stderr)
    out = out.stdout

    texts = {}                      # our kind -> untokenize(kind)
    prec = {}                       # our kind -> group
    prec_points = {g: [] for g in GROUPS}
    members = {c: [] for c in CLASSES}
    points = {c: [] for c in CLASSES}
    for line in out.split("\n"):
        if not line:
            continue
        name, groups, classes, suffixed, text = line.split("\t")
        if name == "CompoundOp":
            groups = "compound_assign"
        groups = groups.split(",") if groups else []
        classes = classes.split(",") if classes else []
        assert len(groups) <= 1, line
        if suffixed != "-":
            assert suffixed.split(",") == groups or not suffixed and not groups, f"a suffix changes the precedence: {line}"
        if name.startswith("U+"):
            p = int(name[2:])
            for g in groups:
                prec_points[g].append(p)
            for c in classes:
                points[c].append(p)
        else:
            texts[name] = julia_string(text)
            if groups:
                prec[name] = groups[0]
            for c in classes:
                members[c].append(name)

    def ranges(ps):
        found = []
        for p in sorted(ps):
            if found and found[-1][1] == p - 1:
                found[-1][1] = p
            else:
                found.append([p, p])
        return found

    def cname(g):
        return "".join(w.capitalize() for w in g.split("_"))

    lines = ["-- The classes of token kinds that Julia's parser tests. Generated by tools/classes.py from",
             f"-- JuliaSyntax under Julia {REFERENCE}: don't edit it by hand.",
             "--",
             "-- A class is a list of kinds, and for `UnicodeOperator`, ranges of code points: each range is",
             "-- its first and last code point.",
             "from Prim.Native.Nat use ℕ, ◌%◌, ◌+◌, ◌/◌",
             "from Rattle.lexer.specs.Unicode use in_ranges",
             "from Rattle.lexer.types use token-Kind as Kind, UnicodeOperator",
             "from Rattle.syntax.types use classes-Prec as Prec",
             "from Rattle.syntax.types use",
             "    " + ", ".join([f"classes-PREC_{g.upper()}" for g in GROUPS if prec_points[g]] +
                           [f"classes-{c.upper()}_POINTS" for c in CLASSES if points[c]]),
             "from Rattle.syntax.types use",
             "    " + ", ".join(["NoPrec"] + [cname(g) for g in GROUPS]),
             "from Rattle.lexer.types use",
             "    " + ", ".join(kinds),
             "from Rattle.lexer.specs.Kinds use code, point",
             "from Rattle.syntax.types use tree-Head as Head, Token as HeadToken",
             "from Rattle.syntax.types use",
             "    " + ", ".join(h for h in variants_of(ROOT / "crates/syntax/src/tree.rt", "Head") if h != "Token"),
             "from text.TextBytes use bytes",
             "from native.Bool use eqb, ltb", "from std.Bool use ◌&&◌", "from std.Bool use Bool, false, true", "from std.List use List, [], ◌∷◌", ""]
    lines += ["-- The UTF-8 encoding of a code point. Past U+1FFFFF, which no character is, the first byte keeps",
              "-- only the bits that fit, so that every byte is below 256.", "abbrev pub utf8 : ℕ → List ℕ",
              "utf8 p = cond (ltb p 128) [ p ] (cond (ltb p 2048) [ 192 + p / 64, 128 + p % 64 ]",
              "    (cond (ltb p 65536) [ 224 + p / 4096, 128 + p / 64 % 64, 128 + p % 64 ]",
              "      [ 240 + p / 262144 % 8, 128 + p / 4096 % 64, 128 + p / 64 % 64, 128 + p % 64 ]))", ""]
    lines += ["-- The precedence of an operator outside ASCII.", "abbrev pub prec_of_point : ℕ → Prec",
              "prec_of_point p ="]
    expr = "NoPrec"
    for g in reversed(GROUPS):
        if prec_points[g]:
            expr = f"cond (in_ranges p classes-PREC_{g.upper()}) {cname(g)} ({expr})"
    lines += ["    " + expr, "",
              "-- The precedence of a kind, as JuliaSyntax's `is_prec_*` tests give it.",
              "unfoldable pub prec : Kind → Prec"]
    for k in kinds:
        if k in prec:
            lines.append(f"prec {k} = {cname(prec[k])}")
    lines += ["prec (UnicodeOperator p) = prec_of_point p", "prec other = NoPrec", ""]
    for c in CLASSES:
        rs = ranges(points[c])
        doc = "the lexer's `optakessuffix`: whether a suffix sets the flag" if c == "takes_suffix_flag" else f"`is_{c}`"
        lines += [f"-- JuliaSyntax's {doc}.", f"unfoldable pub is_{c} : Kind → Bool"]
        for k in kinds:
            if k in members[c]:
                lines.append(f"is_{c} {k} = true")
        if rs:
            lines.append(f"is_{c} (UnicodeOperator p) = in_ranges p classes-{c.upper()}_POINTS")
        lines += [f"is_{c} other = false", ""]
    # The length of an operator's own text, before any suffix.
    lines += ["-- The length in bytes of an operator's own text, before any suffix such as `₁`.",
              "abbrev pub op_length : Kind → ℕ"]
    for k in kinds:
        name = julia_text(k)
        if k in members["operator"] and k != "CompoundOp" and not name.isalnum():
            lines.append(f"op_length {k} = {len(name.encode())}")
    lines += ["op_length (UnicodeOperator p) = cond (ltb p 128) 1 (cond (ltb p 2048) 2 (cond (ltb p 65536) 3 4))",
              "op_length other = 0", ""]
    # The text of each kind, as JuliaSyntax's `untokenize` gives it, for messages.
    lines += ["-- The text of a kind, as JuliaSyntax's `untokenize` gives it, for messages.",
              "abbrev pub kind_text : Kind → List ℕ"]
    for k in kinds:
        if k in texts:
            lines.append(f"kind_text {k} = bytes {antt_string(texts[k])}")
    lines += ["kind_text (UnicodeOperator p) = utf8 p", "kind_text other = []", ""]
    # Precedences: a number for each, to compare them.
    precs = ["NoPrec"] + [cname(g) for g in GROUPS]
    lines += ["-- Whether two precedences are the same.", "abbrev pub prec_code : Prec → ℕ"]
    lines += [f"prec_code {q} = {i}" for i, q in enumerate(precs)]
    lines += ["", "abbrev pub same_prec : Prec → Prec → Bool", "same_prec a b = eqb (prec_code a) (prec_code b)", ""]
    # Heads: a number for each, to compare them.
    heads = variants_of(ROOT / "crates/syntax/src/tree.rt", "Head")
    lines += ["-- A number for each head, to compare them: a token's kind has its code, and the others count",
              "-- from 1000.", "abbrev pub head_code : Head → ℕ", "head_code (HeadToken k) = code k"]
    for i, h in enumerate(heads):
        if h != "Token":
            lines.append(f"head_code {h} = {1000 + i}")
    lines += ["", "-- Whether two heads are the same.", "abbrev pub same_head : Head → Head → Bool",
              "same_head (HeadToken a) (HeadToken b) = eqb (code a) (code b) && eqb (point a) (point b)",
              "same_head a b = eqb (head_code a) (head_code b)", ""]
    text = "\n".join(lines).replace("from std.Bool use Bool, false, true", "from std.Bool use Bool, cond, false, true")
    (ROOT / "crates/syntax/specs/Classes.antt").write_text(text)

    code_of = {k: i for i, k in enumerate(all_kinds)}
    uop = code_of["UnicodeOperator"]
    def table(name, rs, doc):
        flat = [str(x) for a, b in rs for x in (a, b)]
        rows = [", ".join(flat[i:i + 12]) + "," for i in range(0, len(flat), 12)]
        return [f"/// {doc}", f"pub const {name}: [u32; {len(flat)}] = ["] + ["    " + r for r in rows] + ["];", ""]
    def codes(ks):
        return ", ".join(str(code_of[k]) for k in ks)
    precs = ["NoPrec"] + [cname(g) for g in GROUPS]
    rt = ["//! Classes of token kinds that Julia's parser tests. Generated by tools/classes.py from JuliaSyntax under",
          f"//! Julia {REFERENCE}: don't edit it by hand. A class is a list of kinds, and for `UnicodeOperator`, a",
          "//! table of ranges of code points, as the first and last code point of each.", "",
          "use lexer::token::Kind;", "use lexer::kinds::{code, member, point};", "use lexer::unicode::in_ranges;", "",
          "ghost { use Rattle.syntax.specs.Classes as spec };",
          "",
          "/// The precedence of an operator, from loosest to tightest, as JuliaSyntax groups them.",
          "#[derive(Clone, Copy)]", "pub enum Prec {", "    /// Not a binary operator", "    NoPrec,"]
    rt += [f"    {q}," for q in precs if q != "NoPrec"] + ["}", ""]
    for g in GROUPS:
        if prec_points[g]:
            rt += table(f"PREC_{g.upper()}", ranges(prec_points[g]), f"Operators outside ASCII of precedence `{cname(g)}`.")
    for c in CLASSES:
        if points[c]:
            rt += table(f"{c.upper()}_POINTS", ranges(points[c]), f"Operators outside ASCII in `is_{c}`.")
    rt += ["/// The precedence of an operator outside ASCII.", "pub fn prec_of_point(p: u32) -> Prec",
           "    ensures { result ≡ spec.prec_of_point p }", "{"]
    for g in GROUPS:
        if prec_points[g]:
            rt += [f"    if in_ranges(p, &PREC_{g.upper()}) {{", f"        return Prec::{cname(g)};", "    }"]
    rt += ["    Prec::NoPrec", "}", "",
           "/// The precedence of a kind, as JuliaSyntax's `is_prec_*` tests give it.", "pub fn prec(kind: Kind) -> Prec",
           "    ensures { result ≡ spec.prec kind }", "{", "    let c = code(kind);", f"    if c == {uop} {{",
           "        return prec_of_point(point(kind));", "    }"]
    prec_lemma = "NoPrec"
    for g in reversed(GROUPS):
        ks = [k for k in kinds if prec.get(k) == g]
        if ks:
            prec_lemma = f"cond (member (code k) [ {codes(ks)} ]) {cname(g)} ({prec_lemma})"
    for g in GROUPS:
        ks = [k for k in kinds if prec.get(k) == g]
        if ks:
            rt += [f"    if member(c, &[{codes(ks)}]) {{", f"        return Prec::{cname(g)};", "    }"]
    rt += ["    Prec::NoPrec", "}", ""]
    lem = ["-- Each class of kinds is a membership of the kind's number. Generated by tools/classes.py: don't",
           "-- edit it by hand.", "from Rattle.lexer.specs.Kinds use code, member, point",
           "from Rattle.syntax.specs.Classes use prec, prec_of_point, " + ", ".join(f"is_{c}" for c in CLASSES),
           "from Rattle.lexer.specs.Unicode use in_ranges",
           "from Rattle.lexer.types use token-Kind as Kind",
           "from Rattle.syntax.types use classes-Prec as Prec",
           "from Rattle.syntax.types use", "    " + ", ".join(precs),
           "from Rattle.syntax.types use", "    " + ", ".join([f"classes-{c.upper()}_POINTS" for c in CLASSES if points[c]]),
           "from Rattle.lexer.types use", "    " + ", ".join(all_kinds_ctors),
           "from std.Bool use cond, false", "from std.List use [], ◌∷◌", "from std.Path use refl, ◌≡◌", "",
           f"pub prec-code : (k : Kind) → prec k ≡ cond (member (code k) [ {uop} ]) (prec_of_point (point k)) ({prec_lemma})",
           "unfolding prec"]
    lem += [f"prec-code {pat} = refl" for pat in kind_patterns] + [""]
    for c in CLASSES:
        ks = [k for k in kinds if k in members[c]]
        rhs = f"member (code k) [ {codes(ks)} ]" if ks else "false"
        if points[c]:
            rhs = f"cond (member (code k) [ {uop} ]) (in_ranges (point k) classes-{c.upper()}_POINTS) ({rhs})"
        lem += [f"pub is_{c}-code : (k : Kind) → is_{c} k ≡ {rhs}", f"unfolding is_{c}"]
        lem += [f"is_{c}-code {pat} = refl" for pat in kind_patterns] + [""]
        rt += [f"/// JuliaSyntax's `is_{c}`.", f"pub fn is_{c}(kind: Kind) -> bool", f"    ensures {{ result ≡ spec.is_{c} kind }}", "{"]
        if points[c]:
            rt += ["    let c = code(kind);", f"    if c == {uop} {{", f"        return in_ranges(point(kind), &{c.upper()}_POINTS);", "    }"]
            rt += [f"    member(c, &[{codes(ks)}])" if ks else "    false"]
        else:
            rt += [f"    member(code(kind), &[{codes(ks)}])" if ks else "    false"]
        rt += ["}", ""]
    rt += ["/// A message's bytes, from a literal.", "pub fn bytes_of(text: &[u8]) -> Vec<u8>", "    ensures { result ≡ text.now }", "{",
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
           "    ensures { result ≡ spec.kind_text kind }", "{", "    match kind {"]
    for pat, k in zip(kind_patterns, all_kinds):
        if k == "UnicodeOperator":
            rt.append("        Kind::UnicodeOperator(p) => utf8_of(p),")
        elif k in texts:
            lit = texts[k].encode()
            rt.append(f"        Kind::{k} => bytes_of(&[{', '.join(str(b) for b in lit)}]),")
        else:
            rt.append(f"        Kind::{k} => Vec::new(),")
    rt += ["    }", "}", ""]
    (ROOT / "crates/syntax/src/classes.rt").write_text("\n".join(rt))
    (ROOT / "crates/syntax/lemmas/Classes.antt").write_text("\n".join(lem))
    print({g: len(prec_points[g]) for g in GROUPS}, {c: (len(members[c]), len(points[c])) for c in CLASSES})

main()
