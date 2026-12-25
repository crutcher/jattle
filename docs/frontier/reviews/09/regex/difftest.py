"""The regex coverage spike for RFC 09: classify the regexes that Julia 1.14.0-rc1's Base and in-tree
stdlibs write, then difftest proto.py against Julia's own Regex (oracle.jl) on those patterns and on
random patterns from the RFC's subset.

Usage: python3 difftest.py <julia command> [seed]
Writes cases.tsv, oracle.tsv and report.txt next to this file.
"""

import csv
import collections
import os
import random
import shlex
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from proto import Matcher, Unsupported, PatternError, Budget  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
JULIA = shlex.split(sys.argv[1])
SEED = int(sys.argv[2]) if len(sys.argv) > 2 else 9
rng = random.Random(SEED)

# Subjects: ASCII that Base's patterns care about, and characters where UCP, case folding or bytes
# make a difference: é and É, Σ σ ς, the Kelvin sign and k, long s and s, ß and ẞ, an Arabic-Indic
# digit (Nd), a combining acute (Mn), an undertie (Pc), a no-break space (Zs) and a line separator.
ALPHABET = list("abcABC019.eEf/-+ \n_#") + ["é", "É", "Σ", "σ", "ς", "\u212a", "k", "ſ", "s", "S",
                                           "ß", "ẞ", "\u0663", "\u0301", "\u203f", "\u00a0", "\u2028"]


def random_subject(n=12):
    return "".join(rng.choice(ALPHABET) for _ in range(rng.randint(0, n)))


# Realistic subjects for Base's own patterns.
FLOATS = ["1.5", "-2.25e-8", "1.0f0", "Inf", "NaN", "-0.0", "1.0e10", "1.5f-7", "-Inf32", "0.1",
          "123456.789", "1.0e-5", "NaN16", "Float16(1.5)", "2.5e+20", "5.0e-324", "1.7976931348623157e308"]
COMPLEX = ["1 + 2im", "1.5 - 2.0im", "NaN + Inf*im", "1.0e-5 + 3.0f0im", "0.0 - 0.0im", "-1 - 1im"]
RATIONAL = ["3//4", "-1//2", "0//1", "1//0", "123//456"]
OTHER = ["#foo#12", "#12", "f#kw#3", "kw##2", "In[12]", "v1.14.0-rc1", "1.2.3+build.5", "v0.1",
         "abc/def//g", "C:\\x\\y", "it's", "say \"hi\" $x `cmd`", "\x1b[31mred\x1b[0m", "libc.so.6",
         "/lib/ld-linux-x86-64.so.2", "libfoo-1.2.dll", "libbar.1.2.dylib", "libbaz.so.1.2.3",
         "x86_64-linux-gnu", "aarch64-apple-darwin20", "freebsd13.2", "a\tb\r\nc\0d"]
REALISTIC = FLOATS + COMPLEX + RATIONAL + OTHER


def load_patterns():
    rows = list(csv.reader(open(os.path.join(HERE, "patterns.tsv")), delimiter="\t"))[1:]
    out = [(r[0], r[2], bytes.fromhex(r[3]).decode("utf-8")) for r in rows]
    dyn = os.path.join(HERE, "dynamic.tsv")
    if os.path.exists(dyn):
        for r in list(csv.reader(open(dyn), delimiter="\t"))[1:]:
            out.append((r[0], r[1], bytes.fromhex(r[2]).decode("utf-8")))
    return out


# Random patterns from the RFC's subset: literals, classes (UCP), \d \w \s, greedy and lazy
# quantifiers, anchors (^ $ \A \z \Z \b), groups and named captures, fixed-width lookbehind, flags
# imsxa. Lookahead is added at a low rate: Base doesn't use it, but it costs nothing here.
SPECIAL = set(".^$*+?()[]{}|\\/")


def lit():
    c = rng.choice(ALPHABET[:-6] + ["é", "Σ", "ς", "\u212a", "ß", "\u0663"])
    if c == "\n":
        return "\\n"
    return "\\" + c if c in SPECIAL else c


def klass():
    items = []
    for _ in range(rng.randint(1, 3)):
        r = rng.random()
        if r < 0.3:
            items.append(rng.choice(["a-c", "0-9", "A-Z", "à-ÿ", "α-ω"]))
        elif r < 0.55:
            items.append(rng.choice(["\\d", "\\w", "\\s", "\\D", "\\W", "\\S"]))
        else:
            c = lit()
            items.append("\\" + c if c in ("]", "^", "-") else c)
    return "[" + ("^" if rng.random() < 0.3 else "") + "".join(items) + "]"


def fixed(depth):
    # A fixed-width body for a lookbehind: no quantifiers, alternatives of one width.
    n = rng.randint(1, 2)
    alts = ["".join(rng.choice([lit, klass, lambda: ".", lambda: rng.choice(["\\d", "\\w"])])()
                    for _ in range(n)) for _ in range(rng.randint(1, 2))]
    return "|".join(alts)


class Gen:
    def __init__(self):
        self.names = 0

    def atom(self, depth):
        r = rng.random()
        if depth > 2:
            r = r * 0.6
        if r < 0.28:
            return lit(), True
        if r < 0.36:
            return ".", True
        if r < 0.46:
            return klass(), True
        if r < 0.52:
            return rng.choice(["\\d", "\\w", "\\s", "\\D", "\\W", "\\S"]), True
        if r < 0.60:
            return rng.choice(["^", "$", "\\b", "\\B", "\\A", "\\z", "\\Z"]), False
        if r < 0.75:
            return "(" + self.alt(depth + 1) + ")", True
        if r < 0.83:
            return "(?:" + self.alt(depth + 1) + ")", True
        if r < 0.88:
            self.names += 1
            return "(?<n%d>" % self.names + self.alt(depth + 1) + ")", True
        if r < 0.95:
            return "(?<" + rng.choice("=!") + fixed(depth) + ")", False
        return "(?" + rng.choice("=!") + self.alt(depth + 1) + ")", False

    def seq(self, depth):
        out = []
        for _ in range(rng.randint(1, 4)):
            a, repeatable = self.atom(depth)
            if repeatable and rng.random() < 0.35:
                a += rng.choice(["*", "+", "?", "{0,2}", "{2}", "{1,}"])
                if rng.random() < 0.3:
                    a += "?"
            out.append(a)
        return "".join(out)

    def alt(self, depth=0):
        return "|".join(self.seq(depth) for _ in range(rng.choices([1, 2, 3], [6, 3, 1])[0]))


def random_flags():
    f = "".join(c for c in "imsx" if rng.random() < 0.2)
    return f + ("a" if rng.random() < 0.15 else "")


# Hand-picked cases, each probing one rule of PCRE2's semantics.
TARGETED = [
    ("(?:(a)|b)+", "", "ab"),          # a capture in a repeated group keeps its last value (not JS)
    ("(a|ab)(c|bcd)(d*)", "", "abcd"),  # priority, not longest
    ("(a?)*", "", "aa"),               # an empty iteration ends the loop and sets the capture
    ("(a*)+", "", "b"),
    ("(a|)*b", "", "aab"),
    ("\\w+", "", "e\u0301\u203f"),      # \w under UCP: Mn and Pc
    ("\\d", "", "\u0663"),
    ("\\s", "", "\u00a0\u2028"),
    ("k", "i", "\u212a"), ("s", "i", "ſ"), ("σ", "i", "ς"), ("ß", "i", "ẞ"), ("é", "i", "É"),
    ("a$", "", "a\n"), ("a\\z", "", "a\n"), ("a\\Z", "", "a\n"), ("^b", "m", "a\nb"), ("^", "m", "a\n"),
    ("a.b", "", "a\nb"), ("a.b", "s", "a\nb"),
    ("\\x1B\\[", "", "\x1b["), ("\\u00e9", "", "é"), ("\\x4", "", "x4"), ("\\U", "", "U"),
    (".", "a", "é"), ("[é]", "a", "é"), ("\\w", "a", "é"), ("é", "ai", "É"),
    ("(?<=\\d)[fF]", "", "1.0f0"), ("(?<!\\\\)\\|", "", "a\\|b|c"),
    ("a b # comment\n c", "x", "abc"), ("[ ]", "x", " "),
    ("(?i)a(?-i)b", "", "AB"), ("(?i:a)b", "", "Ab"), ("a(?i)b|c", "", "C"),
    ("(?<y>\\d+)-(\\d+)", "", "2026-12"),
    ("a{,2}", "", "a{,2}"),
    ("((?!x)|a){0,2}1", "", "a1"), ("((?!x)|a)*1", "", "a1"), ("(|a){0,2}1", "", "a1"),
    ("(?:(b)|a|()){0,3}c", "", "bac"), ("a+ ?", "x", "aaa"), ("a{2} ?", "x", "aaa"),
    ("a {2}", "x", "aaa"), ("a+ {2}", "x", "aaa"), (" {2}", "x", "  "),
]


def proto_result(pat, flags, subject):
    try:
        mt = Matcher(pat, flags)
    except Unsupported as e:
        return "unsupported " + str(e), 0
    except PatternError as e:
        return "error " + str(e), 0
    try:
        r = mt.search(subject)
    except Budget:
        return "budget", mt.steps
    if r is None:
        return "nomatch", mt.steps
    start, end, caps = r
    bs = subject.encode("utf-8")
    if mt.utf:  # code point indices to byte offsets
        to_byte = lambda k: len(subject[:k].encode("utf-8"))
        start, end = to_byte(start), to_byte(end)
        caps = [None if c is None else (to_byte(c[0]), to_byte(c[1])) for c in caps]
    try:
        parts = ["match", str(start), julia_substring(bs, start, end)] + \
                ["-" if c is None else julia_substring(bs, *c) for c in caps]
    except IndexError:
        return "error StringIndexError", mt.steps
    return " ".join(parts), mt.steps


def julia_substring(bs, a, b):
    """What Julia's RegexMatch holds for the bytes a:b (base/regex.jl:441-449):
    SubString(str, a + 1, prevind(str, b + 1)). Under the `a` flag the bytes can split a character:
    an end inside one widens to its last byte, and a start inside one throws StringIndexError."""
    start = lambda k: k < len(bs) and not (0x80 <= bs[k] <= 0xBF)
    j = b
    while j > 0 and not start(j - 1):  # prevind(str, b + 1), as a 0-based start
        j -= 1
    j -= 1
    if a > j:
        return ""
    if not start(a):
        raise IndexError()
    stop = j + 1
    while stop < len(bs) and not start(stop):  # nextind(str, j) - 1
        stop += 1
    return bs[a:stop].hex()


def main():
    patterns = load_patterns()
    report = []
    say = lambda *a: report.append(" ".join(str(x) for x in a))

    # 1. Coverage of the patterns that Base and the stdlibs write.
    say("## Coverage of the regexes in Julia 1.14.0-rc1's base/ and in-tree stdlibs\n")
    feats = {"base": collections.Counter(), "stdlib": collections.Counter()}
    status = {"base": collections.Counter(), "stdlib": collections.Counter()}
    refused = []
    for where, flags, pat in patterns:
        top = "base" if where.startswith("base/") or where.startswith("dynamic:") else "stdlib"
        for f in flags:
            feats[top]["flag " + f] += 1
        try:
            mt = Matcher(pat, flags)
            status[top]["in the subset"] += 1
            for f in mt.features:
                feats[top][f] += 1
        except Unsupported as e:
            status[top]["outside: " + str(e)] += 1
            refused.append((where, str(e), pat))
        except PatternError as e:
            status[top]["pattern error: " + str(e)] += 1
            refused.append((where, "error " + str(e), pat))
    for top in ("base", "stdlib"):
        n = sum(status[top].values())
        say("%s: %d patterns. %s" % (top, n, "; ".join("%s %d" % kv for kv in status[top].most_common())))
        say("  constructs (patterns using each): " +
            ", ".join("%s %d" % kv for kv in sorted(feats[top].items(), key=lambda kv: -kv[1])))
    for where, why, pat in refused:
        say("  refused: %s (%s): %r" % (where, why, pat[:100]))

    # 2. Cases: Base's and the stdlibs' patterns on realistic and random subjects, targeted cases,
    # and random patterns from the subset on random subjects.
    cases = []
    for where, flags, pat in patterns:
        subs = list(REALISTIC) + [random_subject(20) for _ in range(30)]
        for s in subs:
            cases.append(("lib", where, flags, pat, s))
    for pat, flags, s in TARGETED:
        cases.append(("targeted", "targeted", flags, pat, s))
    g = Gen()
    for k in range(2500):
        g.names = 0
        pat = g.alt()
        flags = random_flags()
        for _ in range(6):
            cases.append(("random", "random %d" % k, flags, pat, random_subject()))
    with open(os.path.join(HERE, "cases.tsv"), "w") as io:
        for i, (_, _, flags, pat, s) in enumerate(cases):
            io.write("%d\t%s\t%s\t%s\n" % (i, flags, pat.encode().hex(), s.encode().hex()))
    subprocess.run(JULIA + [os.path.join(HERE, "oracle.jl"), os.path.join(HERE, "cases.tsv"),
                            os.path.join(HERE, "oracle.tsv")], check=True)
    oracle = {}
    for line in open(os.path.join(HERE, "oracle.tsv")):
        i, res = line.rstrip("\n").split("\t", 1)
        oracle[int(i)] = res

    # 3. Compare.
    say("\n## Difftest against Julia 1.14.0-rc1 (PCRE2 10.50)\n")
    tally = collections.defaultdict(collections.Counter)
    examples = collections.defaultdict(list)
    max_steps = collections.Counter()
    for i, (kind, where, flags, pat, s) in enumerate(cases):
        mine, steps = proto_result(pat, flags, s)
        theirs = oracle[i]
        if kind == "lib":
            max_steps[where] = max(max_steps[where], steps)
        if mine.startswith("unsupported"):
            verdict = "outside the subset"
        elif mine == "budget":
            verdict = "budget (10^6 steps) " + ("but Julia errs" if theirs.startswith("error") else "but Julia answers")
        elif mine == "error StringIndexError" and theirs.startswith("error StringIndexError"):
            verdict = "agree (Julia's wrapper throws StringIndexError)"
        elif mine.startswith("error") and theirs.startswith("error"):
            verdict = "agree (both refuse the pattern)"
        elif mine == theirs:
            verdict = "agree"
        else:
            verdict = "DISAGREE"
        tally[kind][verdict] += 1
        if verdict.startswith("DISAGREE") or verdict.startswith("budget") or kind == "targeted":
            examples[(kind, verdict)].append((where, flags, pat, s, mine, theirs))
    for kind in ("lib", "targeted", "random"):
        n = sum(tally[kind].values())
        say("%s: %d cases. %s" % (kind, n, "; ".join("%s %d" % kv for kv in tally[kind].most_common())))
    say("\nMost steps on any one case, per Base pattern (realistic and random subjects):")
    for where, flags, pat in patterns:
        if where.startswith("base/") or where.startswith("dynamic:"):
            say("  %-32s %8d  %r" % (where, max_steps[where], pat[:60]))
    for (kind, verdict), xs in sorted(examples.items()):
        say("\n### %s, %s (%d)" % (kind, verdict, len(xs)))
        for where, flags, pat, s, mine, theirs in xs[:25]:
            say("  %s  pattern %r flags %r subject %r\n    proto:  %s\n    julia:  %s" %
                (where, pat, flags, s, mine, theirs))
    open(os.path.join(HERE, "report.txt"), "w").write("\n".join(report) + "\n")
    print("\n".join(report[:40]))


if __name__ == "__main__":
    main()
