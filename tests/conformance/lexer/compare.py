"""Compares the lexer's tokens with Julia's, for one corpus file.

  compare.py TOKEN_RT EXPECTED < LEXER_OUTPUT

LEXER_OUTPUT is what lex_unproved writes: kind number, code point and length on each line. EXPECTED
is a .tokens file: Julia's kind name and length on each line. The names are mapped as
tools/spec_lex.py maps them.
"""
import re, sys

token_rt, expected_path = sys.argv[1], sys.argv[2]
body = re.search(r"pub enum Kind \{(.*?)^\}", open(token_rt).read(), re.S | re.M).group(1)
kinds = re.findall(r"^\s*(\w+)(?:\(\w+\))?,", body, re.M)
from julia_names import julia_name

mine = []
for line in sys.stdin.read().split("\n"):
    if not line:
        continue
    k, p, n = (int(x) for x in line.split("\t"))
    mine.append((chr(p) if kinds[k] == "UnicodeOperator" else julia_name(kinds[k]), n))
# A third column, "suffix", marks an operator with a suffix such as `+₁`. The length already counts
# the suffix, which is what Jattle's token keeps, so the flag isn't compared.
theirs = [(f[0], int(f[1])) for f in (line.split("\t") for line in open(expected_path, encoding="utf-8").read().split("\n") if line)]
if mine != theirs:
    at = next((i for i, (a, b) in enumerate(zip(mine, theirs)) if a != b), min(len(mine), len(theirs)))
    offset = sum(n for _, n in theirs[:at])
    print(f"{expected_path}: differs at token {at}, byte {offset}")
    print("  lexer:", mine[at:at + 3])
    print("  julia:", theirs[at:at + 3])
    sys.exit(1)
print(f"{expected_path}: {len(mine)} tokens agree")
