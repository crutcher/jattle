#!/usr/bin/env python3
"""Compares the lexer's spec, evaluated by antt, with Julia's own lexer.

Run tools/shell/spec_check.sh first: this uses the project that it sets up under build/specdev.

  spec_lex.py [--binary] FILE...                 each file against Julia
  spec_lex.py [--binary] --fuzz N SEED [ALPHABET]  N random texts, ASCII unless ALPHABET says otherwise
  spec_lex.py --utf8 N SEED                      decoding alone, on N random byte strings

--binary runs the compiled lexer (bazel build //tests/conformance/lexer:lex_unproved first) in place
of evaluating the spec with antt. It is proved to give what the spec gives, and is far faster, so it
suits large fuzzing runs.

"""
import random, re, subprocess, sys, os, tempfile

from toolkit import AnttError, antt_nf, first_difference, julia_command, rattle_variants, require_reference_julia

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT + "/tests/conformance/lexer")
from julia_names import julia_token_name
from crate_dirs import crate_dir, crate_dirs, crate_path, label

def named(text, tokens):
    """Tokens (kind, code point, length) over a text, as Julia 1.14 names them (julia_token_name)."""
    out, at = [], 0
    for k, p, n in tokens:
        out.append((julia_token_name(k, p, bytes(text[at:at + n])), n))
        at += n
    return out

def spec_tokens(texts):
    lines = ["from Rattle.lexer.specs.Lex use lex", "from Rattle.lexer.types use token-Token as Token", "from std.List use List, [], ◌∷◌", ""]
    for i, text in enumerate(texts):
        items = ", ".join(str(b) for b in text)
        lines += [f"t{i} : List Token", f"t{i} = lex " + (f"[ {items} ]" if text else "[]"), ""]
    try:
        outs = antt_nf(lines, [f"t{i}" for i in range(len(texts))])
    except AnttError as e:
        sys.exit(str(e))
    results = [re.findall(r"kind = Rattle\.lexer\.types\.(\w+)(?: (\d+))?; length = (\d+)", out) for out in outs]
    return [named(text, [(k, int(p or 0), int(n)) for k, p, n in r]) for text, r in zip(texts, results)]

def binary_tokens(texts):
    lexer = ROOT + "/bazel-bin/tests/conformance/lexer/lex_unproved"
    kinds = rattle_variants(ROOT + "/" + crate_path("lexer") + "/src/token.rt", "Kind")
    results = []
    for text in texts:
        out = subprocess.run([lexer], input=bytes(text), capture_output=True, check=True).stdout.decode()
        rows = [tuple(int(x) for x in line.split("\t")) for line in out.split("\n") if line]
        results.append(named(text, [(kinds[k], p, n) for k, p, n in rows]))
    return results

DUMP = r'''
const T = Base.JuliaSyntax.Tokenize
for path in ARGS
    text = read(path, String)
    tokens = try
        collect(T.tokenize(text))
    catch e
        # Julia 1.13.5 threw on a word followed by an overlong encoding (#40, fixed in 1.14). Such texts are set aside.
        e isa Base.InvalidCharError || (println(stderr, "on ", repr(text), ": ", sprint(showerror, e)); exit(1))
        print("CRASH\n")
        continue
    end
    for t in tokens
        k = Base.JuliaSyntax.kind(t)
        k == Base.JuliaSyntax.K"EndMarker" && continue
        print(k, '\t', t.endbyte - t.startbyte + 1, '\x1e')
    end
    println()
end
'''

def julia_tokens(texts):
    require_reference_julia()
    with tempfile.TemporaryDirectory() as d:
        paths = []
        for i, text in enumerate(texts):
            paths.append(f"{d}/{i}.jl"); open(paths[-1], "wb").write(bytes(text))
        open(f"{d}/dump.jl", "w").write(DUMP)
        out = subprocess.run(julia_command(f"{d}/dump.jl", *paths), capture_output=True, text=True)
        if out.returncode != 0:
            sys.exit("Julia's lexer failed:\n" + "\n".join(out.stderr.splitlines()[:12]))
    return [None if line == "CRASH" else [(a.split("\t")[0], int(a.split("\t")[1])) for a in line.split("\x1e") if a]
            for line in out.stdout.split("\n")[:len(texts)]]

CLOSERS = {'"', '"""', '`', '```'}

def prime_after_closer(tokens, text=b""):
    """Where Julia's tokens have a `'` right after a literal's closing delimiter, or after a suffixed
    adjoint: there its lexer opens a character, and the spec has the adjoint operator instead (#47
    and #370, ADR 0001 cases 0002 and 0003). In code a delimiter is only followed directly by a `'`
    when it closes a literal."""
    at = 0
    for i in range(1, len(tokens)):
        at += tokens[i - 1][1]
        before = bytes(text[at - tokens[i - 1][1]:at])
        suffixed_prime = tokens[i - 1][0] == "Operator" and before.startswith(b"'")
        if (tokens[i - 1][0] in CLOSERS or suffixed_prime) and tokens[i][0] == "'":
            return i
    return None

def compare(texts):
    bad = crashed = fixed = 0
    for text, mine, theirs in zip(texts, (binary_tokens if BINARY else spec_tokens)(texts), julia_tokens(texts)):
        if theirs is None:
            crashed += 1
            continue
        at = prime_after_closer(theirs, text)
        adjoint = at is not None and at < len(mine) and (mine[at] == ("'", 1) or mine[at][0] == "Operator")
        if at is not None and mine[:at] == theirs[:at] and adjoint:
            # Set aside: the tokens agree up to the `'`, and the spec reads it as the adjoint (with
            # a suffix, an `Operator`).
            fixed += 1
            continue
        if mine != theirs:
            bad += 1
            at = first_difference(mine, theirs)[0]
            offset = sum(n for _, n in theirs[:at])
            print(f"DIFFERS at token {at}, byte {offset}: {bytes(text)[max(0, offset - 10):offset + 12]!r}")
            print("  spec :", mine[at:at + 3]); print("  julia:", theirs[at:at + 3])
    checked = len(texts) - crashed - fixed
    print(f"{checked - bad} of {checked} agree" + (f", and Julia's lexer crashed on {crashed} more" if crashed else "")
          + (f"; {fixed} more were set aside for a ' after a closing delimiter or a suffixed adjoint (#47, #370), and agree up to it" if fixed else ""))
    return bad

CHARS = r'''
for path in ARGS
    for c in read(path, String)
        print(ncodeunits(c), ' ', isvalid(c) ? 1 : 0, ' ', isvalid(c) ? Int(c) : 0, '\x1e')
    end
    println()
end
'''

def compare_utf8(texts):
    require_reference_julia()
    lines = ["from Rattle.utf8.specs use decode", "from Rattle.utf8.types use Decoded", "from Prim.Native.Nat use suc, zero, ℕ, ◌-◌",
             "from native.List use drop, length", "from std.List use List, [], ◌∷◌", "",
             "chars : ℕ → List ℕ → List Decoded", "chars zero text = []", "chars (suc fuel) [] = []",
             "chars (suc fuel) (c ∷ rest) = let d = decode c rest in d ∷ chars fuel (drop (d.width - 1) rest)", ""]
    for i, text in enumerate(texts):
        items = ", ".join(str(b) for b in text)
        lines += [f"t{i} : List Decoded", f"t{i} = chars {len(text)} " + (f"[ {items} ]" if text else "[]"), ""]
    try:
        spec_outs = antt_nf(lines, [f"t{i}" for i in range(len(texts))])
    except AnttError as e:
        sys.exit(str(e))
    with tempfile.TemporaryDirectory() as d:
        paths = []
        for i, text in enumerate(texts):
            paths.append(f"{d}/{i}.bin"); open(paths[-1], "wb").write(bytes(text))
        open(f"{d}/chars.jl", "w").write(CHARS)
        out = subprocess.run(julia_command(f"{d}/chars.jl", *paths), capture_output=True, text=True, check=True)
    theirs = [[tuple(int(x) for x in a.split()) for a in line.split("\x1e") if a.strip()] for line in out.stdout.split("\n")[:len(texts)]]
    bad = 0
    for i, text in enumerate(texts):
        mine = [(int(w), 1 if v == "true" else 0, int(p) if v == "true" else 0) for w, v, p in
                re.findall(r"width = (\d+); valid = std\.Bool\.(\w+); point = (\d+)", spec_outs[i])]
        if mine != theirs[i]:
            bad += 1
            print("DIFFERS:", bytes(text).hex(" "), "\n  spec :", mine, "\n  julia:", theirs[i])
    print(f"{len(texts) - bad} of {len(texts)} agree")
    return bad

BINARY = sys.argv[1] == "--binary"
if BINARY:
    del sys.argv[1]
if sys.argv[1] == "--utf8":
    rng = random.Random(int(sys.argv[3]))
    # Lead bytes of every form, both ends of the continuation range, and the edges of validity.
    interesting = [0x41, 0x7f, 0x80, 0x8f, 0x90, 0x9f, 0xa0, 0xbf, 0xc0, 0xc1, 0xc2, 0xdf, 0xe0, 0xed, 0xef,
                   0xf0, 0xf4, 0xf5, 0xf7, 0xf8, 0xff]
    texts = [[rng.choice(interesting) if rng.random() < 0.7 else rng.randrange(256) for _ in range(rng.randint(0, 16))]
             for _ in range(int(sys.argv[2]))]
    sys.exit(1 if compare_utf8(texts) else 0)
# Pieces for `--fuzz N SEED bidi` (#43): the nine bidirectional controls that Julia's lexer counts (and the
# code points beside them, which it doesn't), with what opens and ends a literal, a chunk or a block
# comment: quotes of each kind, `raw`, `$(` and `)`, a `\` before a line break, LF, CR and CR LF.
BIDI = ["\u202a", "\u202b", "\u202c", "\u202d", "\u202e", "\u2066", "\u2067", "\u2068", "\u2069"]
BIDI_PIECES = BIDI * 3 + ["\u2029", "\u202f", "\u2065", "\u206a", '"', '"""', "`", "```", "'", "raw", "#=", "=#",
                          "#", "\\", "\n", "\r", "\r\n", "$", "$(", ")", "x", " ", "a"]

if sys.argv[1:2] == ["--fuzz"] and sys.argv[4:5] == ["bidi"]:
    rng = random.Random(int(sys.argv[3]))
    texts = [list("".join(rng.choice(BIDI_PIECES) for _ in range(rng.randint(0, 16))).encode())
             for _ in range(int(sys.argv[2]))]
    sys.exit(1 if compare(texts) else 0)
if sys.argv[1] == "--fuzz":
    rng = random.Random(int(sys.argv[3]))
    # An alphabet of `hex:` and hex digits gives raw bytes, such as ones that aren't valid UTF-8.
    given = sys.argv[4] if len(sys.argv) > 4 else None
    alphabet = (bytes.fromhex(given[4:]) if given.startswith("hex:") else given) if given else (
        b"ab_!xe \n\r\t#=-<>.:|&+*/\\^%$~?@,;()[]{}" + b"ifendo")
    if isinstance(alphabet, str):
        # Characters, not bytes, so that a character outside ASCII stays whole.
        texts = [list("".join(rng.choice(alphabet) for _ in range(rng.randint(0, 24))).encode())
                 for _ in range(int(sys.argv[2]))]
    else:
        texts = [[rng.choice(alphabet) for _ in range(rng.randint(0, 24))] for _ in range(int(sys.argv[2]))]
    sys.exit(1 if compare(texts) else 0)
sys.exit(1 if compare([list(open(p, "rb").read()) for p in sys.argv[1:]]) else 0)
