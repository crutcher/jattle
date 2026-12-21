#!/usr/bin/env python3
"""Compares the parser's spec, evaluated by antt, with Julia's own parser.

Run tools/spec_check.sh first: this uses the project that it sets up under build/specdev. The
tokens come from the proved lexer (bazel build //tests/conformance/lexer:lex_unproved first).

  spec_parse.py FILE.jl...                 each file against its .green (and the diagnostics of its
                                           .tree) in the parse corpus, or against Julia elsewhere
  spec_parse.py --corpus [SUBSTRING]       the parse corpus, or the files whose path has SUBSTRING
  spec_parse.py --text 'SOURCE'...         texts against Julia
  spec_parse.py --fuzz N SEED              N random texts against Julia
  -v                                       show the first difference of each file that differs

The trees are compared as tools/green.jl writes them, and the diagnostics by kind, bytes and message.
"""
import glob, os, random, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = os.environ.get("SPEC_PROJECT", ROOT + "/build/specdev")   # where tools/spec_check.sh set up the project
ANTT = os.environ.get("RATTLE", ROOT + "/../rattle") + "/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt"
JULIA = os.path.expanduser("~/.juliaup/bin/julia")
LEXER = ROOT + "/bazel-bin/tests/conformance/lexer/lex_unproved"
DEPTH = 2000   # the nesting limit that the spec is evaluated with
sys.path.insert(0, ROOT + "/tests/conformance/lexer")
from julia_names import julia_name, julia_token_name

def variants(path, enum):
    body = re.search(rf"pub enum {enum} \{{(.*?)^\}}", open(ROOT + path).read(), re.S | re.M).group(1)
    return re.findall(r"^\s*(\w+)(?:\(\w+\))?,", body, re.M)

KINDS = variants("/crates/lexer/src/token.rt", "Kind")
HEAD_NAMES = {
    "StringLit": "string", "Cmdstring": "cmdstring", "CharLit": "char", "MacroName": "macro_name",
    "TypedHcat": "typed_hcat", "TypedVcat": "typed_vcat", "TypedNcat": "typed_ncat",
    "TypedComprehension": "typed_comprehension", "DotEq": ".=", "DotOpEq": ".op=", "DotAndAnd": ".&&",
    "DotOrOr": ".||", "DotPrime": ".'", "StrMacroName": "StrMacroName", "CmdMacroName": "CmdMacroName",
    "Placeholder": "Placeholder", "Error": "error", "ErrorInvalidEscapeSequence": "ErrorInvalidEscapeSequence",
    "ErrorNumericOverflow": "ErrorNumericOverflow", "ErrorOverLongCharacter": "ErrorOverLongCharacter",
    "Tombstone": "TOMBSTONE", "OpEq": "op=", "DotsIdentifier": "DotsIdentifier", "Splat": "...",
}

def kind_name(kind, point):
    return chr(point) if kind == "UnicodeOperator" else julia_name(kind)

def head_name(head):
    """A head as antt prints it, `Token Identifier` or `Token (UnicodeOperator 8901)` or `Call`."""
    head = re.sub(r"[\w-]+\.(?=\w)", "", head)   # qualified names, as `token-Kind.Colon`
    m = re.fullmatch(r"Token \(?(\w+)(?: (\d+))?\)?", head)
    if m:
        return kind_name(m.group(1), int(m.group(2) or 0))
    return HEAD_NAMES.get(head, head.lower())

def untokenize(name, flags):
    """JuliaSyntax's untokenize(head), from julia/julia_parse_stream.jl."""
    s = name
    if flags & 1:
        s += "-t"
    call = flags & (3 << 3)
    s += {1 << 3: "-i", 2 << 3: "-pre", 3 << 3: "-post"}.get(call, "")
    if name in ("nrow", "ncat", "typed_ncat", "DotsIdentifier"):
        n = (flags >> 8) & 0xff
        if n:
            s += f"-{n}"
    else:
        if name in ("string", "cmdstring", "Identifier"):
            if flags & 256:
                s += "-s"
            if flags & 512:
                s += "-r"
        elif name in ("tuple", "block", "macrocall"):
            if flags & 256:
                s += "-p"
        elif name == "quote" and flags & 256:
            s += "-:"
        elif name == "toplevel" and flags & 256:
            s += "-;"
        elif name == "function" and flags & 256:
            s += "-="
        elif name == "struct" and flags & 256:
            s += "-mut"
        elif name == "module" and flags & 256:
            s += "-bare"
        if name in ("tuple", "call", "dotcall", "macrocall", "vect", "curly", "braces", "<:", ">:") and flags & 512:
            s += "-,"
    return s

def leaf_name(head, text):
    """A leaf's name in 1.14, as julia_token_name gives it for a token the parser kept."""
    head = re.sub(r"[\w-]+\.(?=\w)", "", head)
    m = re.fullmatch(r"Token \(?(\w+)(?: (\d+))?\)?", head)
    if not m:
        return head_name(head)
    return julia_token_name(m.group(1), int(m.group(2) or 0), text)

def green_text(nodes, source=b""):
    """The nodes in postorder, as (head, flags, span, descendants, leaf), written as green.jl does;
    the source names the leaves."""
    out = []
    at = [0]
    def write(end, indent):
        head, flags, span, desc, leaf = nodes[end]
        if leaf:
            text = source[at[0]:at[0] + span]
            at[0] += span
            out.append(("  " * indent) + f"{untokenize(leaf_name(head, text), flags)}\t{span}")
            return
        name = untokenize(head_name(head), flags)
        children, i = [], end - 1
        while i > end - 1 - desc:
            if head_name(nodes[i][0]) == "TOMBSTONE":
                i -= 1          # its children are its parent's, as JuliaSyntax reads it
                continue
            children.append(i)
            i -= nodes[i][3] + 1
        out.append(("  " * indent) + f"{name}\t{span}\t{len(children)}")
        for c in reversed(children):
            write(c, indent + 1)
    if nodes:
        write(len(nodes) - 1, 0)
    return "\n".join(out) + "\n"

def tokens_of(source):
    out = subprocess.run([LEXER], input=source, capture_output=True, check=True).stdout.decode()
    rows = [tuple(int(x) for x in line.split("\t")) for line in out.split("\n") if line]
    terms = []
    for k, p, n in rows:
        kind = f"(UnicodeOperator {p})" if KINDS[k] == "UnicodeOperator" else KINDS[k]
        terms.append(f"tok {kind} {n}")
    return terms

NODE = re.compile(r"head = ([^;]*); flags = (\d+); span = (\d+); descendants = (\d+); leaf = std\.Bool\.(\w+)")
DIAG = re.compile(r"first = (\d+); stop = (\d+); warning = std\.Bool\.(\w+); message = ((?:\d+ ∷ )*\[\])")

def spec_parse(sources):
    """The spec's (green text, diagnostics) for each source."""
    lines = ["from Rattle.syntax.specs.Parse use parse_all", "from Rattle.syntax.types use stream-Diagnostic as Diagnostic",
             "from Rattle.syntax.specs.Validate use validate",
             "from Rattle.syntax.types use tree-Node as Node",
             "from Rattle.lexer.types use", "    token-Token as Token, token-Kind as Kind, " + ", ".join(KINDS),
             "from Prim.Native.Nat use ℕ", "from std.List use List, [], ◌∷◌, reverse", "",
             "tok : Kind → ℕ → Token", "tok k n = record { kind = k; length = n }", ""]
    for i, source in enumerate(sources):
        toks = tokens_of(source)
        items = ", ".join(toks)
        src = ", ".join(str(b) for b in source)
        lines += [f"p{i} : List Node × List Diagnostic",
                  f"p{i} = let s = parse_all {DEPTH} " + (f"[ {src} ]" if source else "[]") + " "
                  + (f"[ {items} ]" if toks else "[]") + " in validate s", ""]
    open(f"{S}/src/Try.antt", "w").write("\n".join(lines))
    env = dict(os.environ, ANTT_CACHE_DIR=f"{S}/cache")
    results = []
    for i in range(len(sources)):
        out = subprocess.run([ANTT, "nf", "src/Try.antt", f"p{i}"], cwd=S, env=env, capture_output=True, text=True)
        if out.returncode != 0:
            sys.exit(out.stdout + out.stderr)
        text = out.stdout.replace("\n", " ")
        text = re.sub(r"\s+", " ", text)
        split = text.find("first = ")
        node_part = text if split < 0 else text[:split]
        nodes = [(re.sub(r"Rattle\.(?:lexer|syntax)\.types\.", "", h), int(f), int(sp), int(d), l == "true")
                 for h, f, sp, d, l in NODE.findall(node_part)]
        diags = []
        for first, stop, warning, message in DIAG.findall(text):
            msg = bytes(int(b) for b in re.findall(r"\d+", message)).decode("utf-8", "replace")
            diags.append(("warning" if warning == "true" else "error", int(first) + 1, int(stop), msg))
        results.append((green_text(nodes, sources[i]), diags))
    return results

JULIA_DUMP = r'''
const JS = Base.JuliaSyntax
function print_node(node, indent)
    print("  "^indent, JS.untokenize(JS.head(node); unique=false), '\t', JS.span(node))
    if JS.is_leaf(node)
        println()
        return
    end
    println('\t', length(JS.children(node)))
    for child in JS.children(node)
        print_node(child, indent + 1)
    end
end
for path in ARGS
    stream = JS.ParseStream(read(path, String))
    JS.parse!(stream; rule=:all)
    print_node(JS.build_tree(JS.GreenNode, stream), 0)
    for d in stream.diagnostics
        println("\x1f", d.level, '\t', d.first_byte, '\t', d.last_byte, '\t', d.message)
    end
    println("\x1d")
end
'''

def julia_parse(sources):
    """Julia's (green text, diagnostics) for each source, from one Julia process."""
    with tempfile.TemporaryDirectory() as d:
        paths = []
        for i, source in enumerate(sources):
            paths.append(f"{d}/{i}.jl")
            open(paths[-1], "wb").write(source)
        open(f"{d}/dump.jl", "w").write(JULIA_DUMP)
        out = subprocess.run([JULIA, "--startup-file=no", f"{d}/dump.jl", *paths], capture_output=True, check=True).stdout.decode()
    results = []
    for block in out.split("\x1d\n")[:len(sources)]:
        lines = block.split("\n")
        green = "\n".join(l for l in lines if l and not l.startswith("\x1f")) + "\n"
        diags = []
        for l in lines:
            if l.startswith("\x1f"):
                f = l[1:].split("\t")
                diags.append((f[0], int(f[1]), int(f[2]), f[3]))
        results.append((green, diags))
    return results

def diagnostics_of(tree_text):
    out = []
    for line in tree_text.split("\n"):
        f = line.split("\t")
        if len(f) == 4 and f[0] in ("error", "warning"):
            out.append((f[0], int(f[1]), int(f[2]), f[3]))
    return out

def expected_of(path):
    base = path[:-len(".jl")]
    if os.path.exists(base + ".green"):
        return open(base + ".green", encoding="utf-8").read(), diagnostics_of(open(base + ".tree", encoding="utf-8").read())
    return julia_parse([open(path, "rb").read()])[0]

# Pieces of Julia, joined at random. Most texts won't be valid Julia, which is the point: the parser
# has to agree with Julia's on its errors too.
PIECES = ["a", "b", "x", "f", "A", "1", "2.0", "0x1", "1e5", "+", "-", "*", "/", "^", "=", "==", "<", "<:", ":",
          "::", "->", "=>", ".", "'", "?", "...", "&&", "||", "!", "~", "$", "@m", "@doc", "(", ")", "[", "]", "{",
          "}", ",", ";", "\n", " ", " ", " ", "if", "else", "elseif", "end", "for", "in", "while", "function",
          "begin", "let", "try", "catch", "finally", "do", "return", "struct", "where", "const", "global",
          "macro", "module", "import", "using", "export", "quote", "\"s\"", "\"$x\"", "'c'", "`c`", "r\"x\"",
          "#c\n", "+=", ".+", "√", "∈", "→", "abstract type", "mutable struct", "outer", "var\"v\""]

def fuzz_text(rng):
    return "".join(rng.choice(PIECES) for _ in range(rng.randint(1, 14))).encode() + b"\n"

def first_difference(a, b):
    al, bl = a.split("\n"), b.split("\n")
    for i, (x, y) in enumerate(zip(al, bl)):
        if x != y:
            return i, x, y
    return min(len(al), len(bl)), "", ""

CLOSERS = {"Quote", "TripleQuote", "Backtick", "TripleBacktick"}

def prime_after_closer(source):
    """Whether a `'` comes right after a closing quote or backtick, where Jattle reads the adjoint and
    Julia 1.13.5's lexer a character (#47, ADR 0001 case 0002). Such texts are set aside."""
    out = subprocess.run([LEXER], input=source, capture_output=True, check=True).stdout.decode()
    kinds = [KINDS[int(line.split("\t")[0])] for line in out.split("\n") if line]
    return any(a in CLOSERS and b == "Prime" for a, b in zip(kinds, kinds[1:]))

def compare(names, sources, expected, verbose):
    bad = fixed = 0
    for name, source, (mine, mine_d), (theirs, theirs_d) in zip(names, sources, spec_parse(sources), expected):
        if mine == theirs and sorted(mine_d) == sorted(theirs_d):
            continue
        if prime_after_closer(source):
            fixed += 1
            continue
        bad += 1
        if verbose:
            if mine != theirs:
                i, x, y = first_difference(mine, theirs)
                print(f"DIFFERS {name}: tree line {i + 1}\n  spec : {x!r}\n  julia: {y!r}")
            else:
                print(f"DIFFERS {name}: diagnostics\n  spec : {mine_d}\n  julia: {theirs_d}")
        else:
            print(f"DIFFERS {name}")
    checked = len(sources) - fixed
    print(f"{checked - bad} of {checked} agree"
          + (f"; {fixed} more differ only where a ' follows a closing quote (#47), and were set aside" if fixed else ""))
    return bad

def main(args):
    verbose = "-v" in args
    args = [a for a in args if a != "-v"]
    if args and args[0] == "--text":
        sources = [a.encode() for a in args[1:]]
        return compare([repr(a) for a in args[1:]], sources, julia_parse(sources), verbose)
    if args and args[0] == "--fuzz":
        n, seed = int(args[1]), int(args[2])
        rng = random.Random(seed)
        sources = [fuzz_text(rng) for _ in range(n)]
        return compare([repr(x.decode()) for x in sources], sources, julia_parse(sources), verbose)
    if args and args[0] == "--corpus":
        paths = sorted(glob.glob(ROOT + "/tests/conformance/parse/**/*.jl", recursive=True))
        if len(args) > 1:
            paths = [p for p in paths if args[1] in p]
    else:
        paths = args
    sources = [open(p, "rb").read() for p in paths]
    return compare([os.path.relpath(p, ROOT) for p in paths], sources, [expected_of(p) for p in paths], verbose)

if __name__ == "__main__":
    sys.exit(1 if main(sys.argv[1:]) else 0)
