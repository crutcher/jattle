#!/usr/bin/env python3
"""Differential testing of a crate against Julia: generated operations go through the crate's driver
and through Julia, and the results must agree.

    tools/python/difftest.py nat                       the regressions, then 1000 generated cases, seed 1
    tools/python/difftest.py nat --fuzz 20000 --seed 7
    tools/python/difftest.py nat --only mul            only some operations
    tools/python/difftest.py nat --replay '3 1 0 2'    one case, from its stream of choices
    tools/python/difftest.py nat --save                keep each shrunk failure as a regression
    tools/python/difftest.py types --case-timeout 5    report a case the driver takes over 5 s on as too slow
    tools/python/difftest.py types --only subinner --tally    count the answers by operation, and what
                                                       Julia said where the driver refused
    tools/python/difftest.py types --only subarm --refusals yes    also list the refusals where Julia
                                                       said yes, each case decoded where a decoder is known

Each crate has a driver (a Rattle binary that reads `op a b ...` lines with operands in hex), and an
operation table for Julia, `tools/julia/difftest/CRATE.jl`. The regressions in tests/difftest/CRATE/regressions.txt
run every time.

Cases are made as `crates/rattle/check` makes them (docs/design/testing.md): generators draw from a stream of
choices, and the stream is the case. A failure is shrunk by shrinking its stream, so no kind of operand
needs a shrinker of its own, and a shrunk case is always one the generators can make. A failure is
printed as its operation line and its stream, which `--replay` runs again. Regressions are kept as
operation lines, which stay the same when a generator changes and a stream would mean something else.
"""

import argparse
import os
import pathlib
import random
import subprocess
import sys
import threading
import time

from toolkit import ROOT
from toolkit import julia_command
from crate_dirs import crate_path
from jtree import COMPARISON, PREFIX, Node, atom, source, template
# How long one case may take in Julia, in seconds, before the run stops as hung (the first case includes
# Julia's start and compiling).
JULIA_PATIENCE = int(os.environ.get("DIFFTEST_PATIENCE", "300"))

W = 1 << 64


# ---- Choices

class Choices:
    """The stream of choices of one case: drawn at random, or replayed from a stream given. A replayed
    draw takes the next choice, made no larger than its bound, and past the end it gives 0."""

    LIMIT = 8192

    def __init__(self, given=None, rng=None):
        self.given = given
        self.rng = rng
        self.made = []

    def draw(self, top):
        """A number from 0 to `top`."""
        i = len(self.made)
        if i >= self.LIMIT:
            value = 0
        elif self.given is not None:
            value = min(self.given[i], top) if i < len(self.given) else 0
        else:
            value = self.rng.randint(0, top)
        self.made.append(value)
        return value


def more(c, average):
    """Whether a sequence goes on. A 0 ends it, so a sequence shrinks by deleting elements."""
    return c.draw(average) != 0


# Edge values of a word, the simplest first. The same as crates/rattle/check's.
EDGES = [0, 1, 2, W - 1, 1 << 63, (1 << 63) - 1, 1 << 32, (1 << 32) - 1, W - 2, 10]


def edgy_word(c):
    """Any word, an edge value about half the time."""
    pick = c.draw(19)
    if pick < len(EDGES):
        return EDGES[pick]
    return c.draw(W - 1)


# ---- Julia's operators, one table for every program generator (#605, #749)

ARITH = ["+", "-", "*"]
DIVIDE = ["÷", "%"]
COMPARE = ["==", "!=", "<", "<=", ">", ">="]
BITS = ["&", "|"]
SHIFTS = ["<<", ">>", ">>>"]
LOGIC = ["&&", "||"]
# What each generator's layer takes: M4's syntax, its evaluator (which has `/` with floats), M5's
# statements when they run (`===` for tuples).
OPERATORS = {
    "m4expr": ARITH + ["/", "%", "^"] + COMPARE + LOGIC + ["÷"],
    "m4prog": ARITH + DIVIDE + COMPARE + BITS + ["⊻"] + SHIFTS + ["===", "!=="] + LOGIC + ["≤", "≠"] + ["^"],
    "m5run": ARITH + DIVIDE + COMPARE + BITS + LOGIC + ["==="] + ["^"],
}
# The operators of compound assignment (`x += 1`).
ASSIGN_OPS = {
    "m5prog": ARITH + ["/", "%", "^"] + BITS + ["÷"],
    "m5run": ARITH + DIVIDE + BITS + ["^"],
}


def pick(c, choices):
    """One of `choices`, drawn; the first is the simplest."""
    return choices[c.draw(len(choices) - 1)]


# ---- Operands

def gen_nat(c):
    """A natural of a few limbs, or now and then of many, each limb an edge value about half the time."""
    average = 20 if c.draw(7) == 7 else 3
    n, k = 0, 0
    while k < 64 and more(c, average):
        n += edgy_word(c) << (64 * k)
        k += 1
    return n


def gen_ratio_num(c):
    """A numerator for a ratio's float: any natural, or a small one shifted (ties, exact values)."""
    if c.draw(2) == 0:
        return (2 * c.draw(1 << 20) + 1) << c.draw(60)
    return gen_nat(c)


def gen_ratio_den(c):
    """A denominator for a ratio's float, never 0: a power of ten (a decimal literal), a power of two
    deep enough for subnormals and below, or any natural."""
    k = c.draw(3)
    if k == 0:
        return 10 ** c.draw(400)
    if k == 1:
        return 2 ** c.draw(1200)
    return gen_nat(c) or 1


def gen_f64_print(c):
    """A float's bits for printing: any pattern, or a value where Julia's layout changes (10^-6 to
    10^8, so plain and exponent forms both), short decimals among them, and whole numbers."""
    import struct
    k = c.draw(3)
    if k == 0:
        return gen_f64_bits(c)
    if k == 1:
        x = float(c.draw(10 ** 6)) * 10.0 ** (c.draw(14) - 9)
    elif k == 2:
        x = float(c.draw(1 << 53)) / float(1 << c.draw(60))
    else:
        x = float(c.draw(10 ** 7))
    if c.draw(1):
        x = -x
    return struct.unpack("<Q", struct.pack("<d", x))[0]


def gen_word(c):
    return edgy_word(c)


def gen_codepoint(c):
    """A code point of a `Char` that isn't malformed, 0 to 0x1fffff (#1452): ASCII, Latin-1, the BMP, the
    planes above it, an edge (the surrogates, the last code point and past it), or above 0x1fffff, an
    error to both sides. unicode_check.sh checks every one; this is for regressions and a quick look."""
    k = c.draw(6)
    if k == 0:
        return c.draw(0x7f)
    if k == 1:
        return 0x80 + c.draw(0x7f)
    if k == 2:
        return c.draw(0xffff)
    if k == 3:
        return 0x10000 + c.draw(0xfffff)
    if k == 4:
        return [0xd7ff, 0xd800, 0xdfff, 0xe000, 0xfffd, 0xffff, 0x10ffff, 0x110000, 0x1fffff][c.draw(8)]
    if k == 5:
        return c.draw(0x1fffff)
    return 0x200000 + c.draw(0xff)


def gen_shift(c):
    """A shift or a bit index: small, or near the edge of a limb."""
    if c.draw(1) == 0:
        return c.draw(400)
    return max(0, 64 * c.draw(5) + c.draw(2) - 1)


def gen_exponent(c):
    """A small exponent, so that powers stay a few hundred limbs."""
    return c.draw(20)


# Julia's digits, and characters that aren't digits in any base. No space, sign or `_`, which Julia's
# `parse` reads and `Nat::from_text` doesn't.
TEXT_CHARS = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
NOT_DIGITS = b"!/:@[`{~"


def gen_text(c):
    """Text of up to 8 characters, mostly digits, as a number whose bytes are the text."""
    out = bytearray()
    for _ in range(c.draw(8)):
        if c.draw(9) == 0:
            out.append(NOT_DIGITS[c.draw(len(NOT_DIGITS) - 1)])
        else:
            out.append(TEXT_CHARS[c.draw(len(TEXT_CHARS) - 1)])
    return int.from_bytes(bytes(out), "big")


def gen_signed_text(c):
    """Text as gen_text makes it, after a `-`, a `+` or neither."""
    sign = [b"", b"-", b"+"][c.draw(2)]
    digits = gen_text(c)
    return int.from_bytes(sign + digits.to_bytes((digits.bit_length() + 7) // 8, "big"), "big")


def gen_base(c):
    """A base for digits: a common one, or any from 2 to 62."""
    if c.draw(1) == 0:
        return [2, 10, 16, 8, 36, 62][c.draw(5)]
    return 2 + c.draw(60)


def gen_precision(c):
    """A precision in bits: a common one, or any from 1 to 300."""
    if c.draw(1) == 0:
        return [1, 2, 24, 53, 64, 113, 128, 63, 65][c.draw(8)]
    return 1 + c.draw(299)


def gen_mode(c):
    return c.draw(3)


def gen_bfmode(c):
    """One of Julia's five rounding modes for BigFloat."""
    return c.draw(4)


def gen_f64(c):
    """A Float64's bit pattern, by its fields: a sign, an exponent field at its edges (subnormals and
    zero, the smallest normals, around 1, where integers stop being exact, the largest, and the
    infinities and NaNs) or anywhere, and digits that are edgy or anywhere."""
    sign = c.draw(1)
    if c.draw(1) == 0:
        field = [0, 1, 2, 1022, 1023, 1024, 1075, 1076, 2045, 2046, 2047][c.draw(10)]
    else:
        field = c.draw(2047)
    digits = edgy_word(c) % (1 << 52) if c.draw(1) == 0 else [0, 1, (1 << 52) - 1, 1 << 51][c.draw(3)]
    return (sign << 63) | (field << 52) | digits


def gen_decexp(c):
    """A decimal exponent within BigFloat's DECIMAL_LIMIT (30000): small, a few hundred, or near it."""
    negative = c.draw(1) == 1
    k = c.draw(2)
    n = c.draw(30) if k == 0 else c.draw(400) if k == 1 else 30000 - c.draw(20)
    return -n if negative else n


def gen_bigdecexp(c):
    """A decimal exponent at any size Ziv's strategy takes (#253): just past DECIMAL_LIMIT, up to a
    million, near where 10^e leaves MPFR's range (about ±1.388·10^18, overflow above and underflow
    below), or anywhere up to 2^62; and past 2^62, where every value is an overflow or an underflow
    (#1572): just past it, or anywhere up to 2^63."""
    negative = c.draw(1) == 1
    k = c.draw(5)
    if k == 0:
        n = 30000 + c.draw(40)
    elif k == 1:
        n = c.draw(1000000)
    elif k == 2:
        n = 1388255822130839000 + c.draw(1000)
    elif k == 3:
        n = c.draw((1 << 62) - 1)
    elif k == 4:
        n = (1 << 62) - 8 + c.draw(16)
    else:
        n = c.draw((1 << 63) - 1)
    return -n if negative else n


def gen_float_text(c):
    """Text for parse(BigFloat, ...), as a number whose bytes are the text: spaces, a sign, then a word
    (inf, infinity, nan with a tail, @inf@, @nan@) in any case or a number (an optional 0x or 0b
    prefix, digits, a point, and an exponent with e, p or @), then trailing spaces, Unicode ones too.
    Sometimes a byte is replaced with any byte but a digit, 0 included. Exponents mostly have up to four
    digits, and sometimes up to 18, past DECIMAL_LIMIT (Ziv's strategy, #253), or 19 to 30, past 2^62,
    2^64 and 2^66, where every value is an overflow or an underflow (#1572)."""
    out = bytearray()
    for _ in range(c.draw(3) if c.draw(2) == 0 else 0):
        out += [b" ", b"\t", b"\n", b"\x0b", b"\x0c", b"\r"][c.draw(5)]
    out += [b"", b"", b"-", b"+"][c.draw(3)]
    if c.draw(4) == 0:
        word = [b"inf", b"infinity", b"nan", b"@inf@", b"@nan@", b"nan()", b"nan(x_1)", b"nan(", b"infin"][c.draw(8)]
        out += bytes(ch ^ 32 if 97 <= ch <= 122 and c.draw(1) else ch for ch in word)
    else:
        prefix, digits = [(b"", b"0123456789"), (b"0x", b"0123456789abcdefABCDEF"), (b"0X", b"0123456789aF"),
                          (b"0b", b"01"), (b"0B", b"01")][c.draw(4) if c.draw(1) else 0]
        out += prefix
        for _ in range(c.draw(6)):
            out.append(digits[c.draw(len(digits) - 1)])
        if c.draw(1):
            out += b"."
            for _ in range(c.draw(5)):
                out.append(digits[c.draw(len(digits) - 1)])
        if c.draw(1):
            out += [b"e", b"E", b"p", b"P", b"@"][c.draw(4)]
            out += [b"", b"-", b"+"][c.draw(2)]
            for _ in range(c.draw(4) if c.draw(3) else c.draw(18) if c.draw(2) else 19 + c.draw(11)):
                out.append(48 + c.draw(9))
    for _ in range(c.draw(2) if c.draw(2) == 0 else 0):
        out += [b" ", b"\t", "\u00a0".encode(), "\u2000".encode(), "\u3000".encode(), "\u0085".encode(), "\u202f".encode(), "\u2028".encode()][c.draw(7)]
    if out and c.draw(7) == 0:
        # Any byte but a digit, which could lengthen an exponent past the limit.
        b = c.draw(255)
        out[c.draw(len(out) - 1)] = 58 if 48 <= b <= 57 else b
    return int.from_bytes(bytes(out), "big")


def gen_float_literal(c):
    """A float literal as Julia writes one, biased to the edges of Float64's and Float32's ranges:
    decimal (exponent letter e or E, or f for a Float32) or hexadecimal (p), with `_` between some
    digits, a point, and an exponent near where values overflow or round to zero. Some mantissas are
    the edges themselves (the largest Float64, half the least subnormal, ...), at their full length."""

    def digits(alphabet, n):
        out = bytearray()
        for i in range(n):
            if i and c.draw(9) == 0:
                out += b"_"
            out.append(alphabet[c.draw(len(alphabet) - 1)])
        return bytes(out)

    def mantissa(alphabet, edges):
        if c.draw(2) == 0:
            return edges[c.draw(len(edges) - 1)]
        out = b"0." + b"0" * c.draw(30) if c.draw(4) == 0 else b""
        out += digits(alphabet, 1 + c.draw(19))
        if not out.startswith(b"0.") and c.draw(1):
            out += b"." + digits(alphabet, c.draw(12))
        return out

    def exponent(edges, top):
        sign = [b"", b"-", b"+"][c.draw(2)]
        n = edges[c.draw(len(edges) - 1)] + c.draw(4) - 2 if c.draw(3) else c.draw(top)
        return sign + str(max(n, 0)).encode()

    if c.draw(2) == 0:
        edges = [b"1", b"1.8", b"1.fffffffffffff8", b"1.fffffffffffff", b"1.fffffffffffff7", b"1.0000000000001",
                 b"1.fffffe", b"1.ffffff", b"1.fffffefffffff", b"0.8", b"2"]
        return int.from_bytes(b"0x" + mantissa(b"0123456789abcdef", edges) + b"p"
                              + exponent([0, 126, 128, 149, 150, 151, 1022, 1024, 1074, 1075, 1076, 1077], 3000), "big")
    edges = [b"1.7976931348623157", b"1.7976931348623158", b"1.797693134862315807937", b"1.7976931348623159",
             b"2.4703282292062327", b"2.4703282292062328", b"2.470328229206232720882", b"4.9406564584124654",
             b"3.4028235", b"3.40282357", b"1.4012984643", b"7.006492321624085", b"7.0064923216240862", b"1"]
    out = mantissa(b"0123456789", edges)
    if c.draw(4):
        out += [b"e", b"E", b"f"][c.draw(2)] + exponent([38, 39, 45, 46, 50, 307, 308, 309, 310, 323, 324, 325, 330, 400], 1000)
    return int.from_bytes(out, "big")


def gen_escape_text(c):
    """The inside of a string literal, biased to escapes: plain bytes, `\\r\\n` and `\\r`, one-letter
    escapes good and bad, `\\x`, `\\u` and `\\U` with too few, enough or too many hex digits (some out
    of Unicode's range), octal escapes up to and past 255, multi-byte UTF-8, and a `\\` at the end."""
    pieces = [b"a", b"Z", b" ", b"\r\n", b"\r", b"\n", "\u00e9".encode(), "\u2200".encode(), b"\\", b"\\n", b"\\t",
              b"\\e", b"\\q", b"\\$", b"\\\"", b"\\x", b"\\u", b"\\U", b"\\0", b"\\3", b"\\7", b"\\8", b"{"]
    hexes = b"0123456789abcdefABCDEFg"
    out = bytearray()
    for _ in range(c.draw(8)):
        out += pieces[c.draw(len(pieces) - 1)]
        for _ in range(c.draw(9) if c.draw(1) else 0):
            out.append(hexes[c.draw(len(hexes) - 1)])
    return int.from_bytes(bytes(out), "big")


def gen_char_text(c):
    """A character's bytes, as an error token starts with one, then maybe a byte more: control
    characters and the ones `repr` names (`\\e`, `'`, `\\`; not NUL, which a text can't start with here),
    printable ASCII, code points across
    Unicode (unassigned, private use, format characters, the last one), and bad UTF-8: overlong forms,
    surrogates, past U+10FFFF, a lone continuation, and a lead cut short."""
    points = [7, 8, 9, 10, 11, 12, 13, 27, 31, 32, 39, 65, 92, 126, 127, 0x80, 0x85, 0xa0, 0xad, 0xe9, 0x378, 0x200b,
              0x2028, 0x2200, 0xe000, 0xfeff, 0xfffd, 0xffff, 0x10000, 0x1f600, 0xe0001, 0x10ffff]
    bad = [b"\xc0\x80", b"\xc1\xbf", b"\xe0\x80\x80", b"\xed\xa0\x80", b"\xf4\x90\x80\x80", b"\xf8\x88\x80\x80\x80",
           b"\x80", b"\xbf", b"\xc3", b"\xe2\x88", b"\xf0\x9f\x98", b"\xff"]
    k = c.draw(3)
    if k == 0:
        out = bad[c.draw(len(bad) - 1)]
    else:
        p = points[c.draw(len(points) - 1)] if k == 1 else c.draw(0x10ffff)
        if 0xd800 <= p <= 0xdfff or p == 0:
            p = 0xfffd
        out = chr(p).encode("utf-8", "surrogatepass")
    if c.draw(2) == 0:
        out += [b"a", b"\x80", b"\xc3", b"'"][c.draw(3)]
    return int.from_bytes(out, "big")


def gen_char_literal(c):
    """The text between a character literal's quotes (#70): a character's bytes (`gen_char_text`), or
    escapes that make one: `\\x` bytes that form a character, an overlong or cut-short one, or more
    than one; `\\u` and `\\U` across Unicode, surrogates and past U+10FFFF; octal; one-letter
    escapes good and bad; and sometimes a byte or an escape more, which makes it more than one."""
    def hexes(bs):
        return b"".join(b"\\x%02x" % b for b in bs)

    k = c.draw(5)
    if k == 0:
        n = gen_char_text(c)
        out = n.to_bytes((n.bit_length() + 7) // 8, "big")
    elif k == 1:
        # As `\x` escapes: whole characters, overlong, surrogate, past U+10FFFF, cut short, lone.
        forms = [b"\x41", b"\xc3\xa9", b"\xe2\x88\x80", b"\xf0\x9f\x98\x80", b"\xc0\x80", b"\xe0\x80",
                 b"\xe0\x80\x80", b"\xed\xa0\x80", b"\xf4\x90\x80\x80", b"\xf8\x88", b"\xff", b"\x80",
                 b"\x80\x80", b"\xc3", b"\xf0\x9f\x98"]
        out = hexes(forms[c.draw(len(forms) - 1)])
    elif k == 2:
        out = hexes(bytes(c.draw(255) for _ in range(1 + c.draw(4))))
    elif k == 3:
        p = [0, 0x41, 0x7f, 0x80, 0xe9, 0x7ff, 0x800, 0xd7ff, 0xd800, 0xdfff, 0xe000, 0xffff, 0x10000, 0x10ffff,
             0x110000, 0xffffffff, c.draw(0x10ffff)][c.draw(16)]
        digits = b"%x" % p
        if p <= 0xffff and c.draw(1):
            out = b"\\u" + digits[:4]
        else:
            out = b"\\U" + digits[:8]
    else:
        out = [b"\\n", b"\\t", b"\\0", b"\\7", b"\\377", b"\\400", b"\\'", b"\\\\", b"\\q", b"\\", b"\\x",
               b"\\xg", b"\\u", b"\\U110000", b"a", "\u00e9".encode()][c.draw(15)]
    if c.draw(3) == 0:
        out += [b"a", b"\\n", b"\\x80", b"\x80", b"\\"][c.draw(4)]
    return int.from_bytes(out, "big")


def gen_invalid_text(c):
    """An ErrorInvalidUTF8 token's text: one invalid character, or, as a string's text can be, several
    characters with at least one invalid among them, and the ones `escape_string` treats apart (quotes,
    `$`, `\\`, control characters, NUL before an octal digit, a hex digit after an unprintable
    character, printable and unprintable Unicode)."""
    out = bytearray(gen_one_invalid(c))
    for _ in range(c.draw(5) if c.draw(1) else 0):
        k = c.draw(2)
        if k == 0:
            piece = gen_one_invalid(c)
        elif k == 1:
            piece = [b'"', b"$", b"\\", b"\x00", b"0", b"7", b"a", b"F", b"g", b" ", b"\t", b"\n", b"\x1b", b"\x7f", b"\x01"][c.draw(14)]
        else:
            piece = ["\u00e9", "\u0085", "\u200b", "\U000e0001", "\u2200", "\U0001f600", "\u00a0"][c.draw(6)].encode()
        # Before or after; never a NUL first, which the number that carries the text would lose.
        out = bytearray(piece) + out if c.draw(1) and piece[0] != 0 else out + piece
    return int.from_bytes(bytes(out), "big")


def gen_one_invalid(c):
    """One invalid character's bytes: a continuation byte without a lead, `F8` to `FF`, a lead cut
    short, an overlong form, a surrogate, or a code point past U+10FFFF, continuation bytes at random."""

    def cont(lo=0x80, hi=0xbf):
        return bytes([lo + c.draw(hi - lo)])

    k = c.draw(6)
    if k == 0:
        return cont()
    if k == 1:
        return bytes([0xf8 + c.draw(7)])
    if k == 2:
        lead = [0xc2 + c.draw(0xdf - 0xc2), 0xe1 + c.draw(0xec - 0xe1), 0xf1 + c.draw(2)][c.draw(2)]
        need = 1 if lead < 0xe0 else 2 if lead < 0xf0 else 3
        return bytes([lead]) + b"".join(cont() for _ in range(c.draw(need - 1)))
    if k == 3:
        form = [b"\xc0" + cont(), b"\xc1" + cont(), b"\xe0" + cont(0x80, 0x9f) + cont(), b"\xf0" + cont(0x80, 0x8f) + cont() + cont()]
        return form[c.draw(3)]
    if k == 4:
        return b"\xed" + cont(0xa0, 0xbf) + cont()
    lead = [0xf4, 0xf5, 0xf6, 0xf7][c.draw(3)]
    return bytes([lead]) + (cont(0x90, 0xbf) if lead == 0xf4 else cont()) + cont() + cont()


def gen_source_text(c):
    """A few lines of Julia dense with what validate_tokens checks: strings and characters with
    escapes (good and bad, and characters of several), float literals at the range edges, and error
    tokens (invisible and unknown characters, invalid UTF-8, `**`, `1.+2`, a hex float without `p`, an
    unterminated comment, unbalanced bidirectional formatting), among names, calls and assignments."""

    def text(n):
        return n.to_bytes((n.bit_length() + 7) // 8, "big")

    def item():
        k = c.draw(9)
        if k == 0:
            return b'"' + text(gen_escape_text(c)) + b'"'
        if k == 1:
            body = [b"a", b"\\n", b"\\x41", b"\\u2200", b"\\q", b"ab", b"\\777", "\u00e9".encode(), b"\\U110000", b""][c.draw(9)]
            return b"'" + body + b"'"
        if k == 2:
            # A sign before a number is glued onto it, and its value reads past the sign.
            sign = [b"", b"", b"-", b"+", "\u2212".encode()][c.draw(4)]
            return sign + (text(gen_float_literal(c)) if c.draw(1) else str(c.draw(99)).encode())
        if k == 3:
            return ["\u200b".encode(), "\u00a0".encode(), b"\xff", b"\xed\xa0\x80", b"\xf5\x80\x80\x80", "\u2603".encode(), b"\x80"][c.draw(6)]
        if k == 4:
            # Last, bidirectional controls (#43): an unbalanced chunk, a balanced one, an unbalanced block comment.
            return [b"x**y", b"1.+2", b"0x1.8", b"2.x", b"#= open", b"x = 1", b"f(x, 2)", b"[1, 2]",
                    '"a\u202a"'.encode(), '"\u202c\u202a"'.encode(), "#= \u2067 =#".encode()][c.draw(10)]
        return [b"x", b"y", b"f(", b")", b"+", b"=", b"1", b"begin", b"end"][c.draw(8)]

    out = bytearray()
    for i in range(1 + c.draw(5)):
        if i:
            out += [b" ", b"\n", b"; ", b", "][c.draw(3)]
        out += item()
    return int.from_bytes(bytes(out), "big")


def gen_int_literal(c):
    """An integer literal: decimal, or `0x`, `0b` or `0o` and digits, with `_` between some and leading
    zeros, short or past 128 bits."""
    prefix, digits = [(b"", b"0123456789"), (b"0x", b"0123456789abcdefABCDEF"), (b"0b", b"01"), (b"0o", b"01234567")][c.draw(3)]
    out = bytearray(prefix)
    n = 1 + (c.draw(5) if c.draw(1) else c.draw(45))
    for i in range(n):
        if i and c.draw(7) == 0:
            out += b"_"
        out.append(digits[c.draw(len(digits) - 1)])
    if out[0] == 48 and not prefix and len(out) > 1 and c.draw(1):
        out[0] = 49
    return int.from_bytes(bytes(out), "big")


def gen_any_text(c):
    """Julia-shaped text for the tree's shape: brackets, blocks and keywords (balanced or not),
    operators, calls, macros, comments, strings and characters, interpolation, and indented
    triple-quoted strings, whose indentation the parser steals from their chunks."""
    pieces = [b"(", b")", b"[", b"]", b"{", b"}", b",", b";", b"\n", b" ", b"x", b"1", b"2.5", b"begin", b"end", b"if",
              b"elseif", b"else", b"function", b"f(x)", b"=", b"+", b"-", b"*", b"->", b".", b"..", b"...", b"'", b'"s"',
              b'"""\n  a\n  b\n  """', b'"""\n\ta $x\n\t"""', b'```\n  c\n ```', b"@m", b"::", b"<:", b"where", b"for i in 1:2",
              b"let", b"try", b"catch", b"do", b"import A.B", b"using", b"export", b"#c", b"#= c =#", b"$", b":", b"?", b"&&", b"||",
              b"'a'", b"return", b"struct S", b"module M", b"quote", b"\\", b"x...", b".+", b"[1 2; 3 4]", b"(;)", b"a.b", b"`cmd`"]
    out = bytearray()
    for _ in range(1 + c.draw(15)):
        out += pieces[c.draw(len(pieces) - 1)]
        if c.draw(2) == 0:
            out += b" "
    return int.from_bytes(bytes(out), "big")


# ---- Programs as trees (#746): jtree's templates, printed with a layout drawn from the same stream
#
# `gen_m4_program`, `gen_m5_run_program` and `gen_def_run_program` build trees. The printer brackets
# them, so no generator has to know what binds tighter or which operators would lex as one.

def program(c, statements):
    """The program of these statements, printed: each on a line of its own, or after a `;`."""
    lines = []
    for s in statements:
        if lines and c.draw(1):
            lines[-1].append(s)
        else:
            lines.append([s])
    tree = Node("toplevel", tuple(x[0] if len(x) == 1 else Node("toplevel-;", tuple(x)) for x in lines))
    return int.from_bytes(source(tree, c.draw).encode(), "big")


def comparison(c, parts):
    """Operands and the comparisons between them, `[a, "<", b]`. Julia reads `a < b == c` as one chain, so
    an operand that is a comparison mostly joins this one, and is now and then bracketed: chains grow
    as deep as the expression does. A comparison with a tuple stays apart, since in a chain the tuple
    would meet the next operator too."""
    row = []
    for x in parts:
        joins = isinstance(x, Node) and (x.head == "comparison" or x.head == "call-i" and x.children[1].text in COMPARISON)
        if joins and not any(isinstance(y, Node) and y.head.startswith("tuple") for y in x.children) and c.draw(3) != 3:
            row += x.children
        else:
            row.append(x)
    return template("(call-i ?x...)" if len(row) == 3 else "(comparison ?x...)").fill(x=row)


def exponent(c, name, operand):
    """A power's right side (#940): a number, a name, or a sum. Never a negative literal, bare or in
    brackets: Julia gives `x^-1` a method of its own, which Verne refuses."""
    k = c.draw(2)
    return atom(str(c.draw(70))) if k == 0 else name() if k == 1 else template("(call-i 0 + ?a)").fill(a=operand())


def infix(c, op, operand, name=None):
    """`operand() op operand()`; more operands of a `+` or `*` now and then, which are one node in Julia's
    tree (`a + b + c`); and chains of comparisons (`comparison`). `name()` makes a name for `^`'s right
    side (`exponent`), so a generator with `^` gives it."""
    if op in LOGIC:
        return template(f"({op} ?a:x ?b:x)").fill(lambda _: operand())
    if op in COMPARISON:
        return comparison(c, [operand(), op, operand()])
    if op == "^":
        return template("(call-i ?a ^ ?n)").fill(a=operand(), n=exponent(c, name, operand))
    operands = [operand(), operand()]
    while op in ("+", "*") and c.draw(5) == 5:
        operands.append(operand())
    return template("(call-i ?a ?op ?rest...)").fill(a=operands[0], op=op, rest=operands[1:])


def call(f, args):
    """`f(args...)`: a prefix call when that is what Julia reads, as in `+(a)`."""
    head = "call-pre" if f in PREFIX and len(args) == 1 else "call"
    return template(f"({head} ?f ?args...)").fill(f=f, args=args)


def assigns(tree):
    """Whether a tree is an assignment. As a call's argument it would be a keyword argument (#307)."""
    return isinstance(tree, Node) and tree.head == "="


def m4_expr(c, depth):
    """One of M4's expressions, nested `depth` deep."""
    expr = lambda d: m4_expr(c, d)
    k = c.draw(9) if depth > 0 else c.draw(3)
    if k == 0:
        # Decimal most often; hex, octal and binary (#308) now and then.
        n = c.draw(1000)
        # Within 64 bits: Julia makes a wider one a `@uint128_str` macro call, which ast doesn't (#293).
        return [str(n), str(n), str(n), hex(n), oct(n), bin(n), hex(n * 2**50)][c.draw(6)].encode()
    if k == 1:
        return [b"x", b"y", b"zz", b"f"][c.draw(3)]
    if k == 2:
        return [b"true", b"false", b"nothing"][c.draw(2)]
    if k == 3 or k == 4:
        op = pick(c, OPERATORS["m4expr"]).encode()
        sp = b" " if c.draw(1) else b""
        return expr(depth - 1) + sp + op + sp + expr(depth - 1)
    if k == 5:
        # In parentheses: `+` then `+(x;)` would lex as the `++` operator's call.
        return b"(" + [b"-", b"!", b"+"][c.draw(2)] + expr(depth - 1) + b")"
    if k == 6:
        # Parentheses, and now and then a block in them, `(a; b)`, whose parse holds a TOMBSTONE (#308).
        inner = [expr(depth - 1) for _ in range([1, 1, 1, 2, 3][c.draw(4)])]
        return b"(" + b"; ".join(inner) + (b";" if c.draw(7) == 0 else b"") + b")"
    if k == 7:
        # Arguments, now and then a keyword one, bare or in parentheses (`kw` in Julia's Expr, #307).
        def argument():
            if c.draw(4) == 0:
                kw = [b"x", b"y"][c.draw(1)] + b" = " + expr(depth - 1)
                return b"(" + kw + b")" if c.draw(1) else kw
            return expr(depth - 1)
        positional = b", ".join(argument() for _ in range(c.draw(3)))
        if c.draw(4) == 0:
            # Parameters after a `;` (#327): Julia's Expr has them second, `kw` inside.
            params = b", ".join([b"x = " + expr(depth - 1), expr(depth - 1), b"y = " + expr(depth - 1)][:1 + c.draw(2)])
            return b"f(" + positional + b"; " + params + b")"
        return b"f(" + positional + b")"
    return expr(depth - 1) + b" < " + expr(depth - 1) + b" <= " + expr(depth - 1)


def gen_m4_expr(c):
    """M4's expressions (#23, #284): integers (decimal, hex, octal, binary), names, `true`, `false`, `nothing`, arithmetic,
    comparisons and their chains, `!`, unary minus, `&&`, `||`, parentheses and blocks in them, calls and assignment, as
    statements separated by `;` or a line break. Floats wait for the evaluator's rounding (#289)."""
    out = bytearray()
    for i in range(1 + c.draw(2)):
        if i:
            out += [b"; ", b"\n"][c.draw(1)]
        if c.draw(3) == 0:
            out += [b"x", b"y"][c.draw(1)] + b" = "
        out += m4_expr(c, c.draw(4))
    return int.from_bytes(bytes(out), "big")


def gen_m5_program(c):
    """M5's statements (#332) around M4's expressions: `if`/`elseif`/`else`, `?:`, `while`, `for` (with `=`,
    `in` or `∈`, and several iterations), `let`, `begin`, compound assignment, `local`, `global`, `break` and
    `continue`, nested, separated by `;` or line breaks. Half are M4's programs, as before."""
    if c.draw(1):
        return gen_m4_expr(c)
    name = lambda: [b"x", b"y", b"i", b"zz"][c.draw(3)]
    expr = lambda: m4_expr(c, c.draw(2))

    def block(depth):
        sep = [b"; ", b"\n"][c.draw(1)]
        return sep.join(stmt(depth) for _ in range(c.draw(2))) if c.draw(5) else b""

    def stmt(depth):
        k = c.draw(12) if depth > 0 else 0
        if k <= 1:
            return expr()
        if k == 2:
            s = b"if " + expr() + b"\n" + block(depth - 1)
            for _ in range(c.draw(2) if c.draw(1) else 0):
                s += b"\nelseif " + expr() + b"\n" + block(depth - 1)
            if c.draw(1):
                s += b"\nelse\n" + block(depth - 1)
            return s + b"\nend"
        if k == 3:
            return b"(" + expr() + b" ? " + expr() + b" : " + expr() + b")"
        if k == 4:
            return b"while " + expr() + b"\n" + block(depth - 1) + b"\nend"
        if k == 5:
            def spec():
                return name() + [b" = ", b" in ", b" \xe2\x88\x88 "][c.draw(2)] + expr()
            specs = b", ".join(spec() for _ in range(1 + (c.draw(3) == 0)))
            return b"for " + specs + b"\n" + block(depth - 1) + b"\nend"
        if k == 6:
            binds = b", ".join([name(), name() + b" = " + expr()][c.draw(1)] for _ in range(c.draw(2)))
            return b"let " + binds + b"\n" + block(depth - 1) + b"\nend"
        if k == 7:
            return b"begin\n" + block(depth - 1) + b"\nend"
        if k == 8:
            op = pick(c, ASSIGN_OPS["m5prog"]).encode()
            return name() + b" " + op + b"= " + expr()
        if k == 9:
            word = [b"local ", b"global "][c.draw(1)]
            return word + b", ".join([name(), name() + b" = " + expr()][c.draw(1)] for _ in range(1 + c.draw(1)))
        if k == 10:
            return [b"break", b"continue"][c.draw(1)]
        return name() + b" = " + expr()

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt(1 + c.draw(2)) for _ in range(1 + c.draw(2))), "big")


def gen_def_program(c):
    """Function definitions (#656), for ast's conversion: `function f(args) body end`, the short form
    `f(args) = body` (whose body JuliaSyntax wraps in a block unless it is one), `function f end`, with
    arguments plain or annotated (`x::Int`), a return type, `return` with a value or alone (`(return
    nothing)`, #296 layer 6), and calls; the bodies M4's expressions or M5's statements. And type
    definitions (#740): `abstract type`, with and without a supertype, and `struct` and `mutable struct`,
    with fields plain or typed, on one line or several, some with docstrings (spliced, layer 6). A
    definition may have a docstring (`Core.@doc`'s call, layer 6)."""
    fname = lambda: [b"f", b"g", b"+", b"h2"][c.draw(3)]
    arg = lambda: [b"x", b"y", b"x::Int", b"y::Any", b"z::T"][c.draw(4)]
    expr = lambda: m4_expr(c, c.draw(2))

    def sig():
        name = fname()
        head = (b"(" + name + b")") if name == b"+" and c.draw(1) else name
        s = head + b"(" + b", ".join(arg() for _ in range(c.draw(3))) + b")"
        return s + b"::Int" if c.draw(3) == 0 else s

    def body():
        k = c.draw(4)
        if k == 4:
            return [b"return", b"x; return"][c.draw(1)]
        if k == 0:
            return b"return " + expr()
        if k == 1:
            return b"begin " + expr() + b"; " + expr() + b" end"
        if k == 2:
            return b"(" + expr() + b"; " + expr() + b")"
        return expr()

    def typedef():
        t = [b"S", b"P", b"Shape", b"Shape"][c.draw(3)]
        sup = [b"", b" <: Any", b" <: Integer", b" <: S"][c.draw(3)]
        if c.draw(1) == 0:
            return b"abstract type " + t + sup + b" end"
        word = [b"struct ", b"mutable struct "][c.draw(1)]
        fsep = [b"; ", b"\n"][c.draw(1)]
        # A docstring before a field needs a newline after it.
        doc = lambda: [b"", b'"doc"\n', b'"""\n  d\n  """\n', b'"d $x"\n'][c.draw(3)] if fsep == b"\n" else b""
        field = lambda: doc() + [b"a", b"b::Int", b"c::T", b"d::Any"][c.draw(3)]
        return word + t + sup + b"".join(fsep + field() for _ in range(c.draw(2))) + fsep + b"end"

    def stmt():
        k = c.draw(6)
        if k == 6:
            # A docstring before a definition: `Core.@doc`'s call on both.
            return [b'"doc"\n', b'"doc" ', b'"""\ndoc\n"""\n'][c.draw(2)] + [typedef, lambda: sig() + b" = " + body(),
                                                                             lambda: fname()][c.draw(2)]()
        if k == 4:
            return typedef()
        if k == 0:
            return b"function " + sig() + b"\n" + body() + b"\nend"
        if k == 1:
            return b"function " + sig() + b" " + body() + b" end"
        if k == 2:
            return sig() + b" = " + body()
        if k == 3:
            return b"function " + fname() + b" end"
        return fname() + b"(" + b", ".join(expr() for _ in range(c.draw(2))) + b")"

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt() for _ in range(1 + c.draw(2))), "big")


def gen_args_program(c):
    """Arguments fixed by their head's row (#296 layer 2), for ast's conversion: calls, `ref`, `curly`,
    `tuple`, `vect` and `braces`, with `=` arguments (bare and in parentheses), and `parameters`
    after one `;` or several (JuliaSyntax nests them from the end)."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]

    def atom():
        k = c.draw(4)
        if k == 4:
            return b"g(" + name() + b")"
        return [name(), b"1", b"2.5", b"(x + 1)"][k]

    def arg():
        k = c.draw(4)
        if k == 3:
            return name() + b" = " + atom()
        if k == 4:
            return b"(" + name() + b"=" + atom() + b")"
        return atom()

    def params():
        return b"".join(b"; " + b", ".join(arg() for _ in range(c.draw(2))) for _ in range(c.draw(2)))

    def stmt():
        pos = b", ".join(arg() for _ in range(c.draw(3)))
        k = c.draw(5)
        if k == 0:
            return b"f(" + pos + params() + b")"
        if k == 1:
            # A `;` in brackets after a name makes a `typed_vcat`, so `ref` has no `parameters`.
            return name() + b"[" + pos + b"]"
        if k == 2:
            return b"T{" + pos + params() + b"}"
        if k == 3:
            return b"(" + pos + (b"," if pos and c.draw(1) else b"") + params() + b")"
        # `[;]` and `[; x]` are `ncat`s (layer 5), so `vect` and `braces` have an argument first.
        pos = pos or atom()
        if k == 4:
            return b"[" + pos + params() + b"]"
        return b"{" + pos + params() + b"}"

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt() for _ in range(1 + c.draw(2))), "big")


def gen_call_program(c):
    """The rewrites of calls (#296 layer 3), for ast's conversion: a prefix `dotcall` (`f.(x; k=1)`) and
    an operator's (`x .+ y`, `.!x`), postfix `'` and `'ᵀ`, juxtaposition (`2x`), `.op=`, comparisons
    with dotted operators, a one-argument `.` first in a call or `curly` (in parentheses or not) and
    elsewhere, and `do` blocks after calls, with `parameters` and nested in another call; and
    `QuoteNode`s (layer 6): `a.b`'s name, also called (`f.a(x)`) or quoted already (`x.:y`), and quotes
    of names, literals, expressions and dotted operators, coalesced (`:(.=)`, `:.+`) or not (`:(.+)`)."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]
    dot_op = lambda: [b"+", b"*", b"-", b"==", b"<", b"|>", b"\\", b"^"][c.draw(7)]

    def atom():
        k = c.draw(5)
        if k == 4:
            return b"g(" + name() + b")"
        if k == 5:
            return b"(" + name() + b" + 1)"
        return [name(), b"1", b"2.5", name() + b"'"][k]

    def args():
        pos = [atom() for _ in range(c.draw(2))]
        if c.draw(2) == 0:
            pos.append(name() + b"=" + atom())
        text = b", ".join(pos)
        if c.draw(2) == 0:
            text += b"; " + name() + b"=" + atom()
        return text

    def do_block():
        params = [b"", b" " + name(), b" " + name() + b", " + name(), b" (" + name() + b", " + name() + b")"][c.draw(3)]
        return b" do" + params + b"\n " + atom() + b"\nend"

    def quoted():
        k = c.draw(3)
        if k == 0:
            return [b"a.b", b"a.b.c", b"x.:y", b"x.:(.+)", b"x.:(.=)", b"a.$b", b'a."b"', b"A.B.y1"][c.draw(7)]
        if k == 1:
            return name() + b"." + name() + b"(" + args() + b")"
        if k == 2:
            return b":" + [name(), b"1", b"2.5", b"true", b"(" + name() + b")", b"(" + name() + b".b)", b"(:" + name() + b")",
                           b'"s"', b"'c'", b"(" + atom() + b" + 1)"][c.draw(9)]
        # A dotted operator: a syntactic one's (`.=`, `.&&`) is coalesced, in parentheses too.
        op = [b"=", b"&&", b"||", b":=", b"+", b"-", b"~", b"==", b"::"][c.draw(8)]
        return [b":(." + op + b")", b":." + op, b"f(:(." + op + b"))", b":(." + op + b")(1)"][c.draw(3)]

    def expr():
        k = c.draw(13)
        if k == 12:
            return quoted()
        if k == 0:
            return b"f.(" + args() + b")"
        if k == 1:
            return atom() + b" ." + dot_op() + b" " + atom()
        if k == 2:
            return [b".!", b".-", b".+", b".\xe2\x88\x9a"][c.draw(3)] + atom()
        if k == 3:
            # `'ᵀ` is a postfix operator other than the adjoint.
            return atom() + [b"'", b"''", b"'\xe1\xb5\x80"][c.draw(2)]
        if k == 4:
            return [b"2", b"3"][c.draw(1)] + [name(), b"(" + name() + b" + 1)", name() + b"'", name() + b"^2"][c.draw(3)]
        if k == 5:
            return [name(), name() + b"[1]"][c.draw(1)] + b" ." + [b"+", b"*", b"-", b"^"][c.draw(3)] + b"= " + atom()
        if k == 6:
            ops = [b"<", b".<", b"==", b".==", b"<=", b".!="]
            return atom() + b"".join(b" " + ops[c.draw(5)] + b" " + atom() for _ in range(1 + c.draw(2)))
        if k == 7:
            return b"." + dot_op() + b"(" + atom() + b", " + atom() + b")"
        if k == 8:
            return b"(." + dot_op() + b")(" + atom() + b", " + atom() + b")"
        if k == 9:
            return [b"f(.+)", b"T{.+}", b"(.+)", b".*", b"x = .-", b"f.(.+)", b"T{(.+)}"][c.draw(6)]
        if k == 10:
            return b"f(" + args() + b")" + do_block()
        if k == 11:
            return b"h(f(" + args() + b")" + do_block() + b")"
        # A call of no arguments but its `do` block. (`f(x, y -> y)`, whose `->` is no `do` block,
        # waits on layer 4's `->`: ast's test has it.)
        return b"f()" + do_block()

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(expr() for _ in range(1 + c.draw(2))), "big")


def gen_name_program(c):
    """Names and definitions (#296 layer 4), for ast's conversion: macro calls (`@m`, `@.`, with and
    without parentheses, with a `do` block), `var"…"`, `module` and `baremodule`, `local` and `global`
    with `const` or a tuple, `import` and `using` paths, `where` with braces, `->` with each shape of
    arguments, the anonymous `function (xs...)`, and `try` with each set of clauses."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]

    def atom():
        return [name(), b"1", b"g(" + name() + b")", b"(" + name() + b" + 1)"][c.draw(3)]

    def macro():
        # Through a dotted name, Julia quotes the macro's name: `(. A (QuoteNode @m))` (layer 6).
        m = [b"@m", b"@.", b"@show", b"@A.m", b"A.@m", b"@A.B.m", b"A.@.", b"@A.:m"][c.draw(7)]
        k = c.draw(4)
        if k == 4:
            # String and command macros, through a dotted name too (``A.c`a` `` keeps Julia's `Core.@cmd`
            # call, a `GlobalRef`, layer 6), and bare commands.
            quote = [b'"', b"`", b'"""', b"```"][c.draw(3)]
            prefix = [name(), b"A." + name(), b""][c.draw(2)] if quote in (b"`", b"```") else name()
            return prefix + quote + [b"a", b"x y", b"a\\b", b"", b"ls $x"][c.draw(4)] + quote
        if k == 0:
            return m
        if k == 1:
            return m + b" " + b" ".join(atom() for _ in range(1 + c.draw(1)))
        args = b", ".join(atom() for _ in range(c.draw(2)))
        if c.draw(2) == 0:
            args += b"; " + name() + b"=" + atom()
        do = b" do " + name() + b"\n " + atom() + b"\nend" if k == 3 else b""
        return m + b"(" + args + b")" + do

    def path():
        dots = [b"", b".", b".."][c.draw(2)]
        return dots + b".".join(name().upper() for _ in range(1 + c.draw(2)))

    def arrow():
        left = [name(), b"(" + name() + b")", b"(" + name() + b",)", b"(" + name() + b", " + name() + b")",
                b"(" + name() + b"; " + name() + b"=1)", b"(" + name() + b";)", b"(;" + name() + b"=1)", b"()",
                b"(" + name() + b"...)", b"(" + name() + b"...; " + name() + b"=1)", name() + b"::Int",
                b"(" + name() + b"; " + name() + b")"][c.draw(11)]
        body = [atom(), b"begin " + atom() + b" end"][c.draw(1)]
        k = c.draw(2)
        if k == 0:
            return left + b" -> " + body
        if k == 1:
            return b"f(" + atom() + b", " + left + b" -> " + body + b")"
        return b"g = " + left + b" -> " + body

    def try_stmt():
        clauses = [b"\ncatch " + name() + b"\n " + atom(), b"\ncatch\n " + atom(), b""][c.draw(2)]
        if clauses and c.draw(1):
            clauses += b"\nelse\n " + atom()
        if not clauses or c.draw(1):
            clauses += b"\nfinally\n " + atom()
        return b"try\n " + atom() + clauses + b"\nend"

    def stmt():
        k = c.draw(10)
        if k == 8:
            return arrow()
        if k == 9:
            return try_stmt()
        if k == 10:
            sig = [b"(" + name() + b"...)", b"(" + name() + b"...,)", b"(" + name() + b")", b"(" + name() + b", " + name() + b")",
                   b"(" + name() + b"::Int...)"][c.draw(4)]
            return b"function " + sig + b"\n " + atom() + b"\nend"
        if k == 7:
            return name() + b" where " + [b"T", b"{T}", b"{T, S}"][c.draw(2)]
        if k == 0:
            return macro()
        if k == 1:
            return [b'var"' + name() + b'"', b'var"x y" + 1', b'f(var"a")'][c.draw(2)]
        if k == 2:
            body = b"; ".join(atom() for _ in range(c.draw(2)))
            return [b"module", b"baremodule"][c.draw(1)] + b" M\n" + body + b"\nend"
        if k == 3:
            scope = [b"local", b"global"][c.draw(1)]
            j = c.draw(3)
            if j == 0:
                return scope + b" const " + name() + b" = " + atom()
            if j == 1:
                return scope + b" (" + b", ".join(name() for _ in range(c.draw(2))) + b")"
            if j == 2:
                return scope + b" " + b", ".join(name() for _ in range(1 + c.draw(1)))
            return scope + b" " + name() + b" = " + atom()
        if k == 4:
            j = c.draw(3)
            if j == 0:
                return b"import " + path()
            if j == 1:
                return b"using " + path() + b": " + b", ".join(name() for _ in range(1 + c.draw(1)))
            if j == 2:
                return b"import " + path() + b" as " + name()
            return b"import " + path() + b", " + path()
        params = [b"T", b"{T}", b"{T, S}", b"{T <: Int}", b"{T, S; U}", b"{}"][c.draw(5)]
        if k == 5:
            return b"f(" + name() + b") where " + params + b" = " + atom()
        if k == 6:
            return b"function f(" + name() + b"::T) where " + params + b"\n " + atom() + b"\nend"
        return name() + b" where " + params

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt() for _ in range(1 + c.draw(2))), "big")


def gen_gen_program(c):
    """Generators and n-d arrays (#296 layer 5), for ast's conversion: generators and comprehensions
    (bare, in brackets, typed, as a call's argument) with one to three `for`s of one or two specs each
    (`in`, `=` or `∈`, over a name or a tuple), an `if` after a `for`'s specs; and `ncat`, `nrow` and
    `typed_ncat`, from runs of `;` of each depth between rows, a trailing run, and the empty ones."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]

    def atom():
        return [name(), b"1", b"g(" + name() + b")", b"(" + name() + b" + 1)"][c.draw(3)]

    def spec():
        lhs = [name(), b"(" + name() + b", " + name() + b")"][c.draw(1)]
        return lhs + [b" in ", b" = ", b" \xe2\x88\x88 "][c.draw(2)] + [name().upper(), b"1:3"][c.draw(1)]

    def for_part():
        text = b" for " + b", ".join(spec() for _ in range(1 + c.draw(1)))
        if c.draw(2) == 0:
            text += b" if " + atom()
        return text

    def generator():
        inner = atom() + b"".join(for_part() for _ in range(1 + c.draw(2)))
        return [b"(" + inner + b")", b"[" + inner + b"]", b"T[" + inner + b"]", b"f(" + inner + b")",
                b"sum(" + inner + b")"][c.draw(4)]

    def array():
        k = c.draw(9)
        if k == 9:
            return [b"[;;]", b"[;;;]", b"[1;;]", b"T[;;]", b"[1 2;;;]", b"[;]"][c.draw(5)]
        # A row written with spaces is along the second dimension already, so `;;` can't follow it.
        wide = c.draw(1) == 0
        depths = [1, 3, 4] if wide else [1, 2, 3, 4]
        row = lambda: b" ".join(atom() for _ in range(1 + (c.draw(1) if wide else 0)))
        items = [row()]
        for _ in range(1 + c.draw(3)):
            items.append(b";" * depths[c.draw(len(depths) - 1)])
            items.append(row())
        sep = [b" ", b""][c.draw(1)]
        text = sep.join(items)
        if c.draw(3) == 0:
            text += b";" * (3 if wide else 2 + c.draw(1))
        return [b"", b"T", b"Int"][c.draw(2)] + b"[" + text + b"]"

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join([generator, array][c.draw(1)]() for _ in range(1 + c.draw(2))), "big")


def gen_ast_program(c):
    """For ast's conversion: a seventh each function definitions (`gen_def_program`), heads with rows
    (`gen_args_program`), the rewrites of calls (`gen_call_program`), names and definitions
    (`gen_name_program`), generators and n-d arrays (`gen_gen_program`) and string and character
    literals (`gen_string_program`), the rest M5's programs."""
    k = c.draw(6)
    if k == 0:
        return gen_def_program(c)
    if k == 1:
        return gen_args_program(c)
    if k == 2:
        return gen_string_program(c)
    if k == 3:
        return gen_call_program(c)
    if k == 4:
        return gen_name_program(c)
    if k == 5:
        return gen_gen_program(c)
    return gen_m5_program(c)


def _bytes_of(n):
    return n.to_bytes((n.bit_length() + 7) // 8, "big")


def gen_string_program(c):
    """String and character literals for ast's conversion (#70), a statement or two of `x = ` one: a
    string dense with escapes (`gen_escape_text`); a triple-quoted one whose lines are indented, its
    indentation trivia; a backslash before a newline, which splits a string into chunks; interpolations
    of names and numbers; and characters (`gen_char_literal`). Not an interpolated string literal,
    `"a$("b")"`: ast joins it into the text around it (a known difference, in ast's README)."""

    good = [b"a", b"Z", b" ", "\u00e9".encode(), b"\\n", b"\\t", b"\\\\", b'\\"', b"\\$", b"\\x41", b"\\xe2\\x88\\x80",
            b"\\xff", b"\\u00e9", b"\\U1f600", b"\\ud800", b"\\101", b"\\0", b"\\e"]

    def plain():
        # A quarter texts dense with escapes, good and bad (most bad ones make a parse error); the rest good.
        if c.draw(3) == 0:
            return _bytes_of(gen_escape_text(c)).replace(b'"', b"").replace(b"$", b"")
        return b"".join(good[c.draw(len(good) - 1)] for _ in range(c.draw(6)))

    def literal():
        k = c.draw(5)
        if k == 0:
            return b'"' + plain() + b'"'
        if k == 1:
            indent = [b"", b"  ", b"    ", b"\t", b" \t"][c.draw(4)]
            lines = [plain().replace(b"\n", b"").replace(b"\r", b"") for _ in range(1 + c.draw(3))]
            body = b"".join(indent + line + b"\n" for line in lines)
            return b'"""\n' + body + (indent if c.draw(1) else b"") + b'"""'
        if k == 2:
            return b'"' + plain() + b"\\\n" + [b"", b"  ", b"\t"][c.draw(2)] + plain() + b'"'
        if k == 3:
            parts = [plain(), b"$x", b"$(y)", b"$(1)", b"$(x + 1)", plain()]
            return b'"' + b"".join(parts[c.draw(5)] for _ in range(1 + c.draw(3))) + b'"'
        return b"'" + _bytes_of(gen_char_literal(c)).replace(b"'", b"") + b"'"

    return int.from_bytes(b"\n".join(b"x = " + literal() for _ in range(1 + c.draw(1))), "big")


# The sorts of `gen_def_run_program`'s expressions, each with its simplest values: `Type` is a type as
# a value, `IntType` only `Int` (what `::Type{Int}` takes), `Pair` a `Tuple{Int, Bool}`, and `TypeInt` a type
# and an `Int` in a tuple, a `Tuple{DataType, Int64}`: a type inside a tuple has its kind (#1004).
DEF_VALUES = {
    "Int": ["0", "1", "2", "3", "7", "9", "-2"],
    "Bool": ["true", "false"],
    "Type": ["Int", "Bool"],
    "IntType": ["Int"],
    "Pair": ["(tuple-p 1 true)"],
    "Tuple": ["(tuple-p)", "(tuple-p 1 true)"],
    "TypeInt": ["(tuple-p Int 1)", "(tuple-p Bool 1)"],
}
# A value of the first sort is one of the second.
DEF_WIDER = {("IntType", "Type"), ("Pair", "Tuple")}
# A parameter's annotations, and the sorts of argument each takes.
DEF_ANNOTATIONS = [
    ("?p", list(DEF_VALUES)), ("(::-i ?p Int)", ["Int"]), ("(::-i ?p Bool)", ["Bool"]), ("(::-i ?p Any)", list(DEF_VALUES)),
    ("(::-i ?p DataType)", ["Type"]), ("(::-i ?p (curly Type Int))", ["IntType"]), ("(::-i ?p Type)", ["Type"]),
    ("(::-i ?p (curly Union Int Bool))", ["Int", "Bool"]), ("(::-i ?p (curly Tuple Int Bool))", ["Pair"]),
    ("(::-i ?p (curly Union Bool DataType))", ["Bool", "Type"]),
    ("(::-i ?p (curly Union Bool (curly Tuple Int Bool) (curly Tuple)))", ["Bool", "Pair", "Tuple"]),
    ("(::-i ?p (curly Tuple (curly Union Bool Int) (curly Union Bool (curly Tuple Int))))", ["Pair"]),
    # A type inside a tuple (#1004, #1422): `(Int, 1)` is a `Tuple{DataType, Int}`, so the first takes it and
    # the third does; `Tuple{Type{Int}, Int}` takes no value at all, and its calls are Julia's `MethodError`.
    ("(::-i ?p (curly Tuple DataType Int))", ["TypeInt"]), ("(::-i ?p (curly Tuple (curly Type Int) Int))", ["TypeInt"]),
    ("(::-i ?p (curly Tuple (curly Union Int Type) Int))", ["TypeInt"])]
# The operators that a local may hold (#745), as functions: what each takes and gives.
DEF_HELD = [("+", ["Int", "Int"], "Int"), ("-", ["Int", "Int"], "Int"), ("*", ["Int", "Int"], "Int"),
            ("==", ["Int", "Int"], "Bool"), ("<", ["Int", "Int"], "Bool")]
# How an expression of a sort is made from others: each hole's sort is the type its place needs.
DEF_FORMS = {
    "Int": ["(call-i ?a:Int + ?b:Int)", "(call-i ?a:Int - ?b:Int)", "(call-i ?a:Int * ?b:Int)", "(call-i ?a:Bool + ?b:Int)",
            "(call-i ?a:Int - ?b:Bool)", "(call-i ?a:Int * ?b:Bool)", "(call-i ?a:Int + ?b:Int ?c:Int)", "(call-i ?a:Int * ?b:Int ?c:Int)",
            "(call-i ?a:Int & ?b:Int)", "(call-i ?a:Int | ?b:Int)"],
    "Bool": ["(call-i ?a:Int < ?b:Int)", "(call-i ?a:Int < ?b:Int)", "(call-i ?a:Bool < ?b:Int)", "(call-i ?a:Int == ?b:Int)",
             "(comparison ?a:Int < ?b:Int < ?c:Int)", "(comparison ?a:Int == ?b:Int < ?c:Int)",
             "(comparison ?a:Int < ?b:Int == ?c:Int < ?d:Int)",
             "(call-i ?a:Bool == ?b:Bool)", "(call-i ?a:Bool & ?b:Bool)", "(call-i ?a:Bool | ?b:Bool)",
             "(call-i ?a:Type == ?b:Type)", "(call-i ?a:Tuple == ?b:Tuple)"],
}


def gen_def_run_program(c):
    """Programs with function definitions to run (#656): one to three definitions, long and short forms,
    with no parameters to two, plain or typed (`Int`, `Bool`, `Any`), a name now and then defined
    again (a redefinition, or a second method), `return` from an `if`, and a body's own local; then
    calls of them, printed. A body calls only functions defined before it, by other names, and none
    whose bodies can call back to it, so no call recurses, even through a redefinition, and every
    program ends. Type values (`Int`, `Bool`) are arguments too, and `::DataType`, `::Type{Int}` and
    `::Type` annotations, so that calls dispatch on `Core.TypeEgal{T}` (#655). `Union{…}` and
    `Tuple{…}` annotations, with the tuples `(1, true)` and `()` (#739), and curlies inside them
    (#764), `Type{Int}` among them, with `(Int, 1)` and `(Bool, 1)`: a type inside a tuple has its kind,
    so `Tuple{Type{Int}, Int}` takes neither (#1004). Now and then a default for the last parameter, or both, and calls that leave them out
    (#739): a parameter then sometimes has the function's own name, or the name of a function or a
    global that its default reads, and a default may assign an earlier parameter (#745). Or a Vararg
    last parameter (`b...`, `b::Int...`), called with one argument fewer or more (#739). A body or a
    `let` may call through a local that holds a function (#745), now and then one that an argument
    assigns, or that is undefined. Ends with `nothing`, so that no function is the outcome.

    Expressions are typed (#752): each is made for a sort, from forms whose holes have the sorts their
    places need, and a call passes what the callee's signature takes. Now and then one is of any sort
    instead, so some calls still have no method, or two that are ambiguous (both `MethodError`)."""
    T = template
    signatures = {}  # (name, its annotations) -> the calls it takes: (name, argument sorts, result's sort)
    calls = {}  # name -> the names its methods' bodies call
    fits = lambda have, want: have == want or (have, want) in DEF_WIDER

    def reaches(n, target):
        """Whether calling `n` can reach `target`, through the bodies defined so far."""
        seen, todo = set(), [n]
        while todo:
            x = todo.pop()
            if x == target:
                return True
            if x not in seen:
                seen.add(x)
                todo.extend(calls.get(x, ()))
        return False

    def value(sort):
        return T(pick(c, DEF_VALUES[sort])).fill()

    def astray(sort):
        """The sort asked for, or now and then any."""
        return pick(c, list(DEF_VALUES)) if c.draw(15) == 15 else sort

    def able(me, scope=()):
        """The calls that a body of `me` may make: a redefinition must not close a cycle, so to no
        function whose bodies can call back to `me`; nor to one that a parameter's name in `scope`
        hides. Outside a definition `me` is None."""
        hidden = {me, *(p for p, _ in scope)}
        return [x for group in signatures.values() for x in group if x[0] not in hidden and not reaches(x[0], me)]

    def through_local(me, called, value, scope=()):
        """The two statements of a call through a local `t` (#745), and the sort it gives. The call is of
        the function's arity, or one more. Now and then its first argument assigns `t`, which doesn't
        change what is called, or `t` is undefined. `value(sort)` makes an argument."""
        def held():
            some = able(me, scope)
            f, takes, gives = pick(c, some if some and c.draw(3) else DEF_HELD)
            called.add(f)
            return f, takes, gives
        f, takes, gives = held()
        args = [value(s) for s in takes] + ([value("Int")] if c.draw(7) == 0 else [])
        if args and c.draw(3) == 0:
            args[0] = T("(block-p (= t ?f) ?a)").fill(f=held()[0], a=args[0])
        local = T("(local t)").fill() if c.draw(7) == 0 else T("(local (= t ?f))").fill(f=f)
        return [local, call("t", args)], gives

    def definition():
        me = pick(c, ["f", "g", "h"])
        called = set()

        def expr(sort, depth, scope):
            """An expression of a sort, over the parameters in `scope` (each a name and its sort)."""
            sort = astray(sort)
            make = lambda s: expr(s, depth - 1, scope)
            k = c.draw(4) if depth > 0 else 0
            if k == 1 or k == 2:
                forms = DEF_FORMS.get(sort)
                if forms:
                    return T(pick(c, forms)).fill(make)
            if k == 3:
                some = [x for x in able(me, scope) if fits(x[2], sort)]
                if some:
                    f, takes, _ = pick(c, some)
                    called.add(f)
                    return call(f, [make(s) for s in takes])
            if k == 4:
                return T("(? ?c:Bool ?a ?b)").fill(make, a=make(sort), b=make(sort))
            near = [p for p, s in scope if fits(s, sort)]
            return atom(pick(c, near)) if near and c.draw(3) else value(sort)

        def default(name, sort, before):
            """A parameter's default (#739). It may read the parameters before it; now and then it
            assigns one, or reads the global of its own parameter's name (#745)."""
            k = c.draw(5)
            if k == 0 and name in global_names:
                return atom(name)
            made = expr(sort, 1, before)
            if k == 1 and before:
                p, s = pick(c, before)
                return T("(block-p (= ?p ?v) ?a)").fill(p=p, v=value(s), a=made)
            return made

        # Its parameters, each with an annotation, and the sort that the body reads it as.
        names = ["a", "b"][:c.draw(2)]
        annotated, takes = [], []
        for _ in names:
            text, sorts = pick(c, DEF_ANNOTATIONS)
            annotated.append(text)
            takes.append(pick(c, sorts))
        # Now and then the last has a default, or both have, or it takes the rest of the arguments as a
        # tuple (#739).
        k_last = c.draw(4) if names else 3
        defaults = k_last in (0, 4)
        if defaults and len(names) == 2 and c.draw(2) == 0:
            # A parameter with the function's own name: the shorter method still calls the function (#745).
            names[0] = me
        both = defaults and len(names) == 2 and c.draw(2) == 0
        named = None
        if defaults and c.draw(2) == 0:
            # A parameter with the name of a function that its default calls (#745).
            before = list(zip(names, takes))[:-1]
            some = able(me, before)
            some = [x for x in some if fits(x[2], takes[-1])] or some
            if some:
                f, wants, _ = pick(c, some)
                called.add(f)
                names[-1], named = f, call(f, [expr(s, 0, before) for s in wants])
        typed = [T(text).fill(p=p) for text, p in zip(annotated, names)]
        scope = list(zip(names, takes))
        accepts = [takes]
        if defaults:
            last = named or default(names[-1], takes[-1], scope[:-1])
            typed[-1] = T("(= ?p ?v)").fill(p=typed[-1], v=last)
            accepts.append(takes[:-1])
            if both:
                typed[0] = T("(= ?p ?v)").fill(p=typed[0], v=default(names[0], takes[0], []))
                accepts.append([])
        elif k_last == 1:
            text, each = pick(c, [("?p", "Int"), ("(::-i ?p Int)", "Int"), ("(::-i ?p Bool)", "Bool")])
            annotated[-1] = f"(... {text})"
            typed[-1] = T(annotated[-1]).fill(p=names[-1])
            accepts = [takes[:-1] + [each] * n for n in (1, 0, 2)]
            scope[-1] = (names[-1], "Tuple")
        sig = T("(call ?f ?params...)").fill(f=me, params=typed)
        gives = pick(c, ["Int", "Bool", "Int", "Bool", "Type", "Tuple"])
        k = c.draw(3)
        if k < 3:
            body = expr(gives, 2 + c.draw(1), scope)
        else:
            # Mostly plain values, so that more calls have a method.
            body, gives = through_local(me, called, lambda s: value(astray(s)) if c.draw(3) else expr(s, 1, scope), scope)
        if k == 3:
            tree = T("(function ?sig (block ?body...))").fill(sig=sig, body=body)
        elif k == 0:
            tree = T("(function-= ?sig ?body)").fill(sig=sig, body=body)
        elif k == 1:
            tree = T("(function ?sig (block (local (= t ?body)) t))").fill(sig=sig, body=body)
        else:
            tree = T("(function ?sig (block (if ?c (block (return ?early))) ?body))").fill(
                sig=sig, body=body, c=expr("Bool", 1, scope), early=expr(gives, 1, scope))
        calls.setdefault(me, set()).update(called)
        # A definition with the same annotations replaces the one before.
        signatures[me, tuple(annotated)] = [(me, a, gives) for a in accepts]
        return tree

    # Now and then a global with a parameter's name.
    global_names = [n for n in ("a", "b") if c.draw(3) == 3]
    statements = [T("(= ?x ?v)").fill(x=n, v=value(pick(c, list(DEF_VALUES)))) for n in global_names]
    statements += [definition() for _ in range(1 + c.draw(2))]
    plain = lambda sort: value(astray(sort))
    for _ in range(1 + c.draw(2)):
        f, takes, _ = pick(c, able(None))
        if c.draw(1) == 0:
            shown = T("(let (block) (block ?body...))").fill(body=through_local(None, set(), plain)[0])
        else:
            shown = call(f, [plain(s) for s in takes])
        statements.append(T("(call println ?a)").fill(a=shown))
    return program(c, statements + [atom("nothing")])


def cyclic_prints(c):
    """Up to three mutable instances, each field set to a number or to one of them, bare, in a tuple or in
    an immutable struct, so that they often hold themselves; then each printed (#836)."""
    count = 1 + c.draw(2)
    one = lambda: b"c%d" % c.draw(count - 1)
    held = lambda: [b"1", one(), b"(" + one() + b",)", b"(" + one() + b", 2)", b"K(" + one() + b")", b"K((" + one() + b", :s))",
                    b"(K(" + one() + b"), " + one() + b")"][c.draw(6)]
    stmts = [b"mutable struct C\n    x\n    y\nend", b"struct K\n    x\nend"]
    stmts += [b"c%d = C(0, 0)" % k for k in range(count)]
    for k in range(count):
        stmts.append(b"c%d.x = " % k + held())
        if c.draw(1):
            stmts.append(b"c%d.y = " % k + held())
    stmts += [b"println(c%d)" % k for k in range(count)]
    stmts.append(b"println(" + held() + b")")
    stmts.append(b"println(" + one() + b".x)")
    return stmts


def gen_type_run_program(c):
    """Programs that ask about types (#740, layer 3b): up to three abstract types and two structs, each
    under a builtin abstract type or one defined before it; then `typeof(v)`, `isa(v, T)`, `v isa T`,
    `S <: T` and `R <: S <: T` printed, over values (integers, floats, `Bool`s, `nothing`, tuples, the
    structs' instances, built with an integer or a float the converting constructor converts, functions, symbols, tuples that hold
    types, #1004) and types (builtin, concrete and abstract, `Function`, `Symbol`, curly ones
    (`Union{…}`, `Tuple{…}`, `Type{Int}`, nested), and the defined
    ones). A type's own type (`typeof(Int)`, its kind). A struct's field by its name (`S0(3).x`), and its type (`fieldtype(S0, 1)`, `fieldtype(S0, :x)`), and
    `fieldtype` of tuples and unions (#836).
    `convert(T, v)` among Int64, Float64 and Bool, to abstract types, whether or not `v` is in them, and to
    `Union{Nothing, T}` (#836; an inexact one
    is an `InexactError`). A quarter of them also print mutable structs whose fields hold one another, bare, in
    tuples and in structs (`cyclic_prints`, #836). Now and then a type is called (#1052). Now and then it ends with a `TypeError` (`isa` or `<:` given a value that isn't
    a type) or a `FieldError`."""
    abstract = [b"Any", b"Real", b"Number", b"Integer", b"Signed", b"AbstractFloat"]
    types = abstract + [b"Int", b"Int64", b"Bool", b"Float64", b"Nothing", b"Function", b"Unsigned",
             b"Union{Int, Bool}", b"Union{Nothing, Float64}", b"Tuple{}", b"Tuple{Int, Bool}", b"Tuple{Integer, Any}",
             b"Type{Int}", b"Union{Int, Tuple{Bool}}", b"Symbol", b"Union{Symbol, Nothing}", b"Tuple{Type{Int}, Int}",
             b"Tuple{DataType, Int}", b"Tuple{Type, Any}", b"Tuple{Union{Type{Bool}, Tuple{Type{Int}}}, Int}"]
    values = [b"1", b"-7", b"2.5", b"true", b"nothing", b"(1, true)", b"(2.0,)", b"((1, 2), nothing)", b"+", b"isa", b"println",
              b":x", b"(:a, 1)", b"(Int, 1)", b"(Union{Int, Bool}, 1)", b"(Union{}, 1)", b"((Int,), 2)"]
    stmts = []
    for k in range(c.draw(3)):
        name = b"A%d" % k
        stmts.append(b"abstract type " + name + b" <: " + abstract[c.draw(len(abstract) - 1)] + b" end")
        abstract.append(name)
        types.append(name)
    structs = []
    for k in range(c.draw(2)):
        name = b"S%d" % k
        stmts.append(b"struct " + name + b" <: " + abstract[c.draw(len(abstract) - 1)] + b"\n    x::Int\nend")
        types.append(name)
        values.append(name + [b"(%d)", b"(%d.0)", b"(%d.5)"][c.draw(2)] % c.draw(9))
        structs.append(name)
    ty = lambda: types[c.draw(len(types) - 1)]
    val = lambda: values[c.draw(len(values) - 1)]
    conv_types = [b"Int", b"Int64", b"Float64", b"Bool", b"Real", b"Number", b"Any", b"Integer", b"Signed",
                  b"AbstractFloat", b"Union{Nothing, Int}", b"Union{Nothing, Float64}", b"Union{Bool, Nothing}",
                  b"Union{Nothing, Integer}", b"Union{Signed, Nothing}", b"Union{Nothing, AbstractFloat}"]
    conv_values = [b"1", b"0", b"-7", b"2.5", b"2.0", b"0.0", b"-0.0", b"1.0", b"true", b"false", b"9007199254740993"]
    for _ in range(1 + c.draw(5)):
        k = c.draw(7)
        if k == 0:
            stmts.append(b"println(typeof(" + (val() if c.draw(2) else ty()) + b"))")
        elif k == 1:
            stmts.append(b"println(isa(" + val() + b", " + ty() + b"))")
        elif k == 2:
            stmts.append(b"println(" + val() + b" isa " + ty() + b")")
        elif k == 3:
            stmts.append(b"println(" + ty() + b" <: " + ty() + b")")
        elif k == 4 and structs:
            stmts.append(b"println(" + structs[c.draw(len(structs) - 1)] + b"(%d).x)" % c.draw(9))
        elif k == 5:
            stmts.append(b"println(convert(" + conv_types[c.draw(len(conv_types) - 1)] + b", " + conv_values[c.draw(len(conv_values) - 1)] + b"))")
        elif k == 6 and structs:
            s = structs[c.draw(len(structs) - 1)]
            of = [s, s, b"Tuple{" + s + b", Int}", b"Union{" + s + b", Nothing}", b"Union{" + s + b", Tuple{Bool}}",
                  b"Union{" + s + b", Tuple{Union{Int, Nothing}, " + s + b"}}", b"Union{" + s + b", Type{Int}}",
                  b"Union{Type{" + s + b"}, Union{Type{Bool}, " + s + b"}}"][c.draw(7)]
            stmts.append(b"println(fieldtype(" + of + (b", 1))" if of.startswith(b"Tuple") else [b", 1))", b", :x))"][c.draw(1)]))
        elif k == 7:
            of = [b"Tuple{Int, Bool}", b"Tuple", b"Tuple{Tuple{}, Type{Int}}", b"Union{Tuple{Int, Real}, Tuple{Bool, Symbol, Any}}",
                  b"Union{Nothing, Tuple{Union{Int, Bool}, Float64}}", b"Union{Type{Int}, Tuple{Bool, Int}}",
                  b"Union{Tuple, Type{Bool}, Type{Int}}"][c.draw(6)]
            stmts.append(b"println(fieldtype(" + of + [b", 1))", b", 2))"][c.draw(1)])
        else:
            stmts.append(b"println(" + ty() + b" <: " + ty() + b" <: " + ty() + b")")
    if c.draw(4) == 0:
        # A type called, by its name or as a parameter's value (#1052), but no struct: one under a number
        # type differs from Julia (#1070, #1071).
        t = [x for x in types if x not in structs]
        v = [x for x in values if not x.startswith(b"S")]
        call = t[c.draw(len(t) - 1)], v[c.draw(len(v) - 1)]
        if c.draw(1):
            stmts.append(b"mk(T, x) = T(x)")
            stmts.append(b"println(mk(%s, %s))" % call)
        else:
            stmts.append(b"println(%s(%s))" % call)
    if c.draw(3) == 0:
        stmts += cyclic_prints(c)
    if c.draw(7) == 0:
        stmts.append([b"isa(1, 3)", b"Int <: 2", b"2 <: Int", b"isa(nothing, 1.5)", b"(1, 2).x", b"nothing.y",
                      b"(S0(1)).y" if structs else b"true.z", b"fieldtype(Tuple{Int, Bool}, 3)", b"fieldtype(Int, 1)",
                      b"fieldtype(S0, 2)" if structs else b"fieldtype(Bool, 0)", b"fieldtype(3, 1)", b"fieldtype(Type{Int}, 1)",
                      b"fieldtype(Union{Int, Tuple{Bool}}, :x)", b"fieldtype(Real, 1)", b"fieldtype(Tuple, -1)",
                      b"fieldtype(Tuple{}, 1.5)", b"fieldtype(Union{Type{Int}, Type{Bool}}, :x)",
                      b"fieldtype(Union{Type{Int}, Tuple{Bool}}, 2)", b"fieldtype(Union{Type{Int}, Bool}, 1.0)",
                      b"fieldtype(Union{Type{Int}, Bool}, :x)"][c.draw(19)])
    return int.from_bytes(b"\n".join(stmts), "big")


def gen_closure_run_program(c):
    """Programs with closures to run (#1578): anonymous functions (`x -> …`, `(x, y) -> …`, typed
    parameters, `function (x) … end`) assigned to globals, a closure passed to a function, a local
    function in a `let`, a closure in a method's body and in another closure's body, a tuple of closures;
    then calls of them, printed. Each closure's type is named from Main's counter, so the order of
    statements matters to the names, which print now and then (`println(f)`, its type, in a tuple). No
    closure reads a variable of an enclosing scope (captures aren't lowered yet), and none is called with
    arguments it has no method for (verne doesn't show that `MethodError` yet): `run` doesn't take
    refusals."""
    small = lambda: b"%d" % c.draw(9)

    def body(params):
        p = lambda: params[c.draw(len(params) - 1)]
        forms = [p() + b" + " + small(), p() + b" * " + small() + b" - " + small(), b"div(" + p() + b", 2)",
                 b"rem(" + p() + b", 3)", b"(" + p() + b" < " + small() + b")", b"-" + p()]
        if len(params) > 1:
            forms.append(params[0] + b" - " + params[1])
        return pick(c, forms)

    def anon(name):
        k = c.draw(4)
        if k == 0:
            return name + b" = x -> " + body([b"x"])
        if k == 1:
            return name + b" = (x, y) -> " + body([b"x", b"y"])
        if k == 2:
            return name + b" = (x::Int) -> " + body([b"x"])
        if k == 3:
            return name + b" = function (x)\n    " + body([b"x"]) + b"\nend"
        return name + b" = x -> (inner = y -> " + body([b"y"]) + b"; inner(x) + 1)"

    stmts = []
    for k in range(1 + c.draw(3)):
        name = b"f%d" % k
        form = c.draw(5)
        if form <= 2:
            stmt = anon(name)
            stmts.append(stmt)
            two = b"(x, y)" in stmt
            stmts.append(b"println(" + name + b"(" + b", ".join([small()] * (2 if two else 1)) + b"))")
            if c.draw(1):
                # Printed (layer 3): its name, its type, or shown in a tuple.
                stmts.append(pick(c, [b"println(" + name + b")", b"println(typeof(" + name + b"))", b"println((" + name + b", 1))"]))
        elif form == 3:
            shown = pick(c, [b"", b"\n    println(g)", b"\n    println(typeof(g))"])
            stmts.append(b"let a = " + small() + b"\n    g(z) = " + body([b"z"]) + b"\n    println(g(" + small() + b"))" + shown + b"\nend")
        elif form == 4:
            stmts.append(b"function h" + name + b"(a)\n    k = x -> " + body([b"x"]) + b"\n    k(a) + 1\nend")
            stmts.append(b"println(h" + name + b"(" + small() + b"))")
        else:
            stmts.append(b"function ap(f, v)\n    f(v)\nend")
            stmts.append(b"println(ap(x -> " + body([b"x"]) + b", " + small() + b"))")
    if c.draw(3) == 0:
        stmts.append(b"pair = (x -> x + 1, x -> x * 2)\nsecond = pair[2]\nprintln(second(" + small() + b"))")
    stmts.append(b"nothing")
    return int.from_bytes(b"\n".join(stmts) + b"\n", "big")


def gen_lower_run_program(c):
    """For lowering's runs: a quarter programs with definitions (`gen_def_run_program`), a quarter with
    closures (`gen_closure_run_program`, #1578), the rest M5's."""
    k = c.draw(3)
    if k == 0:
        return gen_def_run_program(c)
    if k == 1:
        return gen_closure_run_program(c)
    return gen_m5_run_program(c)


def gen_scope_known(c):
    """Which of x, y, z and i are globals before the TLE, as a bitmask (#334)."""
    return c.draw(15)


def gen_scope_tle(c):
    """One top-level expression over M5's scope constructs (#334): assignments, compound ones, reads,
    `local` and `global` (with and without values), destructuring (`a, b = v`, nested, and after
    `local` or `global`, #378), `let` (no, one or two bindings), `for` (one or two specs, over `1:2`, some
    `outer`, #338),
    `while false`, `if` and `begin`, nested, and powers by a negative literal, which verne refuses to run
    but resolves (#940). Loops end, so that Julia's include does."""
    name = lambda: [b"x", b"y", b"z", b"i"][c.draw(3)]
    expr = lambda: [name(), b"1", name() + b" + 1", b"(" + name() + b" = 1)^-1"][c.draw(3)]

    def block(depth):
        return b"\n".join(stmt(depth) for _ in range(c.draw(2)))

    def pattern():
        return [name() + b", " + name(), b"(" + name() + b", (" + name() + b", " + name() + b"))", name() + b","][c.draw(2)]

    def stmt(depth):
        k = c.draw(10) if depth > 0 else c.draw(4)
        if k == 0:
            if c.draw(3) == 0:
                # Now and then from a tuple literal, short of the pattern too (Julia's syntax error).
                rhs = [expr(), b"(" + expr() + b",)", b"(1, 2)"][c.draw(2)]
                return pattern() + b" = " + rhs
            return name() + b" = " + expr()
        if k == 1:
            return name() + [b" += 1", b" ^= -1"][c.draw(1)]
        if k == 2:
            return name()
        if k == 3:
            return b"local " + [name(), name() + b" = " + expr(), name() + b", " + name(), pattern() + b" = " + expr(), name() + b" ^= -1"][c.draw(4)]
        if k == 4:
            return b"global " + [name(), name() + b" = " + expr(), pattern() + b" = " + expr(), name() + b" ^= -1"][c.draw(3)]
        if k == 5:
            binds = [b"", b" " + name(), b" " + name() + b" = " + expr(), b" " + name() + b" = " + expr() + b", " + name()][c.draw(3)]
            return b"let" + binds + b"\n" + block(depth - 1) + b"\nend"
        if k == 6:
            spec_var = [b"", b"outer "][c.draw(1) if c.draw(2) == 0 else 0] + name()
            if c.draw(3) == 0:
                spec_var = b"(" + name() + b", " + name() + b")"
            specs = spec_var + b" = 1:2" + ([b"", b", " + name() + b" = 1:2"][c.draw(1)])
            return b"for " + specs + b"\n" + block(depth - 1) + b"\nend"
        if k == 7:
            return b"while false\n" + block(depth - 1) + b"\nend"
        if k == 8:
            return b"if true\n" + block(depth - 1) + b"\nelse\n" + block(depth - 1) + b"\nend"
        return b"begin\n" + block(depth - 1) + b"\nend"

    return int.from_bytes(stmt(1 + c.draw(2)), "big")


def gen_m5_run_program(c):
    """M5 programs that end, to run (#335): M5's statements over Int64, Bool and `nothing`. `if`/`elseif`/`else`,
    `?:`, `while`, `let`, `begin`, `local`, `global`, compound assignment, `break` and `continue` (in loops
    only), `print` and `println`. Each `while` counts on a counter of its own (`k1`, `k2`, `k3` by depth, set
    to 0 just before it), so that it runs at most three times. Tuples (#378) are held only in `tt`, which
    no other expression names, with scalar elements, and meet only indexing, `length`, `==`, `===` and
    printing (nested there): Julia orders tuples with `<`, which M5 doesn't. Destructuring (#378): a
    pattern of distinct names (nested, or after `local` or `global`) from a tuple literal (fewer elements
    than names is Julia's syntax error), from `tt`, or from a scalar. `for` (#338) over a short
    range (of small literals, empty too), a tuple literal, `tt`, or a scalar (a number iterates once,
    `nothing` not at all), with one or two specs, `break` and `continue`, some `outer`, and some a
    pattern of names (#390). `print` and `println` take keyword arguments now and then (#379), inline
    or after a `;`. Implicit multiplication (`2x`, `3(…)`, #395). `^` (#940), but by no negative literal
    (`2^-1`, which Julia gives a method of its own; not supported yet). Not yet: strings, and literals no
    `Int64` holds."""
    T = template
    names = ["x", "y", "i", "zz"]
    name = lambda: atom(pick(c, names))

    def make(depth):
        """What a template's holes ask for, `depth` deep: an expression, a condition, an argument (no
        bare assignment, which would be a keyword there), a name, or a tuple literal."""
        rules = {"expr": expr, "test": test, "arg": argument, "tuple": tuple_lit, "name": lambda _: name()}
        return lambda sort: rules[sort](depth)

    def expr(depth):
        k = c.draw(7) if depth > 0 else c.draw(2)
        below = make(depth - 1)
        if k == 0:
            return atom(pick(c, [str(c.draw(20)), "true", "false", "nothing", "-3"]))
        if k == 1 or k == 2:
            return name()
        if k == 3:
            return infix(c, pick(c, OPERATORS["m5run"]), lambda: expr(depth - 1), name=name)
        if k == 4:
            if c.draw(3) == 0:
                # Implicit multiplication (#395): a number before a name or a bracketed expression.
                return T(pick(c, ["(juxtapose ?n ?a:name)", "(juxtapose ?n ?a:expr)"])).fill(below, n=str(c.draw(9)))
            return T(pick(c, ["(call-pre - ?a:expr)", "(call-pre ! ?a:expr)"])).fill(below)
        if k == 5:
            return comparison(c, [expr(depth - 1), "<", expr(depth - 1), "<=", expr(depth - 1)])
        if k == 6:
            return T("(? ?c:test ?a:expr ?b:expr)").fill(below)
        if k == 7 and c.draw(3) == 0:
            return tuple_expr(depth - 1)
        return T("(= ?x:name ?a:expr)").fill(below)

    def test(depth):
        # A condition: a comparison most often, so that more programs take their branches than stop at
        # a TypeError. Now and then two of them, under an `&&` or an `||`.
        if c.draw(3) == 0:
            return expr(depth)
        if c.draw(23) == 23:
            return infix(c, pick(c, LOGIC), lambda: test(max(depth - 1, 0)))
        return infix(c, pick(c, COMPARE), lambda: expr(depth))

    def argument(depth):
        # An assignment in a call or a tuple is a keyword argument or a named tuple's field: in a
        # block, it is an assignment.
        a = expr(depth)
        return T(pick(c, ["(block ?a)", "(block-p ?a)"])).fill(a=a) if assigns(a) else a

    def call_args():
        # Positional arguments; now and then keyword ones too (#379), inline or after a `;` (a bare
        # name there is `name = name`), their names distinct but now and then (Julia's syntax error,
        # #397).
        args = [argument(c.draw(2)) for _ in range(c.draw(2))]
        if c.draw(3) != 0:
            return args
        left = list(names)
        repeat = c.draw(7) == 0
        take = lambda: pick(c, left) if repeat else left.pop(c.draw(len(left) - 1))
        keyword = lambda: T("(= ?x ?a)").fill(x=take(), a=expr(c.draw(2)))
        for _ in range(c.draw(2)):
            args.insert(c.draw(len(args)), keyword())
        params = [take() if c.draw(2) == 0 else keyword() for _ in range(c.draw(2))]
        return args + ([T("(parameters ?kw...)").fill(kw=params)] if params or c.draw(3) == 0 else [])

    def tuple_of(items):
        return T("(tuple-p-, ?x...)" if len(items) == 1 else "(tuple-p ?x...)").fill(x=items)

    def tuple_lit(depth):
        return tuple_of([argument(c.draw(max(depth, 0))) for _ in range(c.draw(3))])

    def destructure(depth):
        # Distinct names; a tuple literal on the right has at least as many elements as the pattern.
        left = list(names)
        taken = [left.pop(c.draw(len(left) - 1)) for _ in range(2 + c.draw(1))]
        args = lambda n, d: [argument(d) for _ in range(n)]
        if c.draw(2) == 0:
            pattern = T("(tuple ?a ?rest)").fill(a=taken[0], rest=tuple_of(taken[1:]))
            k = c.draw(2)
            rhs = tuple_of([argument(depth), tuple_of(args(len(taken) - 1, 0))]) if k == 0 else None
        else:
            pattern = T("(tuple ?x...)").fill(x=taken)
            k = c.draw(4)
            rhs = (tuple_of(args(len(taken) + c.draw(1), depth)) if k == 0 else tuple_of(taken[::-1]) if k == 3
                   else tuple_of(args(1, depth)) if k == 4 else None)
        if rhs is None:
            rhs = atom("tt") if k == 1 else expr(depth)
        return T(pick(c, ["(= ?p ?v)", "(= ?p ?v)", "(local (= ?p ?v))", "(global (= ?p ?v))"])).fill(p=pattern, v=rhs)

    def tuple_expr(depth):
        def make(sort):
            return {"small": lambda: atom(pick(c, ["0", "1", "2", "3", "-1"])),
                    "count": lambda: atom(pick(c, ["0", "2", "9", "-1", "true", "i"])),
                    "index": lambda: atom(pick(c, ["1", "2", "0", "true", "i"])),
                    "any": lambda: atom(pick(c, ["0", "1", "2", "3", "-1", "true", "false", "i"])),
                    "name": name, "tuple": lambda: tuple_lit(depth), "arg": lambda: argument(depth)}[sort]()
        if c.draw(3) == 0:
            # #405: `first`/`last` of a range and a count, and several indices (trailing `1`s).
            forms = [["(call length (call first (call-i ?a:small : ?b:small) ?n:count))",
                      "(call length (call last (call-i ?a:small : ?b:small) ?n:count))"],
                     ["(ref (call-i ?a:small : ?b:small) ?i:index ?j:index)"], ["(ref ?x:name ?i:index ?j:index)"]]
        else:
            forms = [["(ref tt ?i:any)"], ["(call length tt)", "(call length ?t:tuple)"],
                     ["(call-i tt == ?t:tuple)", "(call-i tt != ?t:tuple)", "(call-i tt === ?t:tuple)"],
                     ["(ref ?t:tuple ?i:index)"], ["(call length ?a:arg)"]]
        return T(pick(c, pick(c, forms))).fill(make)

    def printed(args):
        return call(pick(c, ["print", "println"]), args)

    def block(depth, loop):
        return [s for _ in range(c.draw(3)) for s in stmt(depth, loop)]

    def iterand():
        # Something short.
        k = c.draw(3)
        if k == 0:
            return T("(call-i ?a : ?b)").fill(a=str(c.draw(3)), b=str(c.draw(3)))
        return tuple_lit(1) if k == 1 else atom("tt") if k == 2 else expr(1)

    def iterations():
        if c.draw(3) == 0:
            # A pattern of distinct names takes each element apart (#390).
            a, b = pick(c, [("x", "y"), ("i", "zz"), ("y", "i")])
            over = pick(c, ["(tuple-p (tuple-p ?a:arg ?b:arg) (tuple-p ?c:arg ?d:arg))", "tt", "(tuple-p-, (tuple-p ?a:arg ?b:arg))"])
            specs = [T("(in (tuple-p ?x ?y) ?over)").fill(x=a, y=b, over=T(over).fill(make(1)))]
        else:
            outer = c.draw(3) == 0 and c.draw(1) == 1
            specs = [T("(in (outer ?x) ?over)" if outer else "(in ?x ?over)").fill(x=name(), over=iterand())]
        if c.draw(3) == 0:
            specs.append(T("(in ?x ?over)").fill(x=name(), over=iterand()))
        return specs

    def branches(depth, loop):
        """What follows an `if`'s condition: its block, and now and then `elseif`s and an `else`."""
        out = [T("(block ?body...)").fill(body=block(depth, loop))]
        k = c.draw(3)
        if k == 1:
            out.append(T("(block ?body...)").fill(body=block(depth, loop)))
        elif k > 1:
            out.append(T("(elseif ?c ?rest...)").fill(c=test(c.draw(2)), rest=branches(depth, loop)))
        return out

    def stmt(depth, loop):
        """One statement, as a list: a `while` comes with the statement that sets its counter."""
        value = lambda sort: {"name": lambda _: name(), "expr": expr, "test": test}[sort](c.draw(2))
        if c.draw(5) == 0:
            # Tuples: `tt` set, printed (nested too), or read; or a destructuring.
            if c.draw(2) == 0:
                return [destructure(1)]
            k = c.draw(2)
            if k == 0:
                return [T("(= tt ?a:tuple)").fill(make(1))]
            if k == 1:
                return [printed([T(pick(c, ["tt", "?a:tuple", "(tuple-p ?a:tuple tt)"])).fill(make(1))])]
            return [tuple_expr(1)]
        k = c.draw(11) if depth > 0 else c.draw(3)
        if k == 0:
            return [T("(= ?x:name ?a:expr)").fill(value)]
        if k == 1:
            op = pick(c, ASSIGN_OPS["m5run"])
            right = exponent(c, name, lambda: expr(0)) if op == "^" else expr(c.draw(1))
            return [T("(op= ?x:name ?op ?a)").fill(value, op=op, a=right)]
        if k == 2:
            return [printed(call_args())]
        if k == 3:
            # Now and then an `&` (#405): Julia's invalid syntax, ahead of the statement's other errors.
            return [expr(c.draw(3)) if c.draw(31) else T("(call print (& ?x:name))").fill(value)]
        if k == 4:
            return [T("(if ?c:test ?rest...)").fill(value, rest=branches(depth - 1, loop))]
        if k == 5 and c.draw(1) == 0:
            return [T("(for (iteration ?specs...) (block ?body...))").fill(specs=iterations(), body=block(depth - 1, True))]
        if k == 5 or k == 6:
            # The counter bounds the loop whatever the rest of the condition is: `&&` is the root, and
            # the printer brackets an `||` under it.
            count = "(call-i (= ?k (call-i ?k + 1)) <= 3)"
            t = T(pick(c, [f"(while {count} (block ?body...))", f"(while (&& {count} ?c:test) (block ?body...))"]))
            counter = f"k{4 - depth}"
            return [T("(= ?k 0)").fill(k=counter), t.fill(make(c.draw(1)), k=counter, body=block(depth - 1, True))]
        if k == 7:
            binds = [T(pick(c, ["?x:name", "(= ?x:name ?a:expr)"])).fill(make(c.draw(1))) for _ in range(c.draw(2))]
            return [T("(let (block ?binds...) (block ?body...))").fill(binds=binds, body=block(depth - 1, loop))]
        if k == 8:
            return [T("(block ?body...)").fill(body=block(depth - 1, loop))]
        if k == 9:
            return [T(pick(c, [f"({word} {what})" for word in ("local", "global")
                               for what in ("?x:name", "(= ?x:name ?a:expr)", "?x:name ?y:name")])).fill(make(c.draw(1)))]
        if loop:
            return [T(pick(c, ["(break)", "(continue)"])).fill()]
        return [T("(= ?x:name ?a:expr)").fill(value)]

    # Most programs set the names first, so that fewer stop at an UndefVarError.
    first = [] if c.draw(3) == 0 else [T(t).fill() for t in (
        "(= x 1)", "(= y 2)", "(= i 0)", "(= zz true)", "(= tt (tuple-p 1 2.5 nothing))")]
    return program(c, first + [s for _ in range(1 + c.draw(3)) for s in stmt(3, False)])


def gen_m4_program(c):
    """Programs for M4's evaluator (#286): statements, as `;` or line breaks, of Int64, Bool and
    `nothing` expressions over the builtins `eval` has, globals `x` and `y` (and `z`, never set),
    comparison chains, `&&`, `||`, `begin` blocks, and `print` and `println`; half of them with
    floats, `/` and the conversions. No wide literals or other functions: those are Unsupported, by
    design (#293)."""
    ops = OPERATORS["m4prog"]
    # Not `&(..)`: Julia reads it as the old `ccall` address syntax, an error.
    calls = ["div", "rem", "mod", "fld", "cld", "xor", "println", "print", "+", "*", "|"]

    # Half the programs have floats, `/` and the conversions.
    with_floats = c.draw(1) == 1
    if with_floats:
        ops = ops + ["/"]
        calls = calls + ["Float64", "Int64", "Bool"]

    def literal():
        k = c.draw(11 if with_floats else 8)
        if k >= 9:
            return pick(c, ["1.5", "0.1", "5.0e-5", "1.0e300", "-0.0", "3.0"])
        if k < 7:
            return str(c.draw(20))
        return ["9223372036854775807", "-9223372036854775808", "4611686018427387904"][k - 7]

    def expr(depth):
        k = c.draw(10) if depth > 0 else c.draw(2)
        make = lambda _: expr(depth - 1)
        if k == 0:
            return atom(literal())
        if k == 1:
            return atom(pick(c, ["x", "y", "x", "y", "x", "y", "true", "z"]))
        if k == 2:
            return atom(pick(c, ["true", "false", "nothing"]))
        if k in (3, 4, 5):
            return infix(c, pick(c, ops), lambda: expr(depth - 1), name=lambda: atom("x"))
        if k == 6:
            return template("(call-pre ?op ?a:expr)").fill(make, op=pick(c, ["-", "!", "~", "+"]))
        if k == 7:
            return template(pick(c, ["?a:expr", "(block-p ?a:expr)", "(block-p ?a:expr ?b:expr)"])).fill(make)
        if k == 8:
            return call(pick(c, calls), arguments(depth - 1))
        if k == 9:
            return comparison(c, [expr(depth - 1), "<", expr(depth - 1), "<=", expr(depth - 1)])
        return template("(= ?x ?a:expr)").fill(make, x=pick(c, ["x", "y"]))

    def arguments(depth):
        """Up to three arguments, now and then a keyword one (#307), which no builtin takes. Each name
        once in a call, since a repeated one is an error in Julia's lowering: an assignment that would
        repeat one is in a block."""
        names, args = ["x", "y"], []
        for _ in range(c.draw(3)):
            a = expr(depth)
            if assigns(a):
                if a.children[0].text in names:
                    names.remove(a.children[0].text)
                else:
                    a = template("(block-p ?a)").fill(a=a)
            elif names and c.draw(9) == 0:
                a = template("(= ?x ?a)").fill(x=names.pop(), a=a)
            args.append(a)
        return args

    def statement():
        k = c.draw(5)
        if k < 2:
            return template("(= ?x ?a)").fill(x=pick(c, ["x", "y"]), a=expr(c.draw(3)))
        if k == 2:
            return call("println", arguments(c.draw(2)))
        if k == 3:
            return template("(block ?body...)").fill(body=[statement() for _ in range(1 + c.draw(1))])
        return expr(c.draw(3))

    # Most programs set `x` and `y` first, so that fewer stop at an UndefVarError.
    first = [] if c.draw(3) == 0 else [
        template("(= x ?a)").fill(a=literal()),
        template("(= y ?a)").fill(a=pick(c, ["true", "false", literal()]))]
    return program(c, first + [statement() for _ in range(1 + c.draw(4))])


def gen_shift_count(c):
    """An Int64 shift count as a word: small, around 64, negative (shifting the other way), or any."""
    k = c.draw(3)
    if k == 0:
        return c.draw(70)
    if k == 1:
        return W - 1 - c.draw(70)
    if k == 2:
        return [63, 64, 65, 127, 128][c.draw(4)]
    return edgy_word(c)


# The fixed-width integers (#1645): a type's code (0 UInt8, 1 Int8, … 8 UInt128, 9 Int128); a word of up
# to 128 bits, an edge of some width about half the time (each side cuts it to the type's width); and a
# signed shift count, small, around a width, or large.
FIXED_EDGES = sorted({e for k in (8, 16, 32, 64, 128) for e in
                      (0, 1, 2, (1 << (k - 1)) - 1, 1 << (k - 1), (1 << (k - 1)) + 1, (1 << k) - 1, (1 << k) - 2)})


def gen_fix_kind(c):
    return c.draw(9)


def gen_fix_word(c):
    pick = c.draw(3)
    if pick == 0:
        return FIXED_EDGES[c.draw(len(FIXED_EDGES) - 1)]
    if pick == 1:
        return c.draw(300)
    return c.draw((1 << [8, 16, 32, 64, 128][c.draw(4)]) - 1)


def gen_fix_count(c):
    k = c.draw(3)
    if k == 0:
        n = c.draw(20)
    elif k == 1:
        n = [7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129][c.draw(14)]
    elif k == 2:
        n = c.draw(1000)
    else:
        n = c.draw((1 << 63) - 1)
    return -n if c.draw(1) else n


F64_EDGES = [0, 1 << 63, 0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000000, 0xfff8000000000000,
             0x7ff8000000000001, 0xfff8000000000002, 0x7ff0000000000001, 0xfff0000000000003, 0x7ff7ffffffffffff,
             0x0000000000000001, 0x8000000000000001, 0x000fffffffffffff, 0x0010000000000000, 0x7fefffffffffffff,
             0xffefffffffffffff, 0x3ff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x3fe0000000000000]


def gen_f64_bits(c):
    """A Float64's bits: zeros, infinities, quiet and signalling NaNs with payloads and either sign,
    subnormals, the extremes, ±1, or any bits."""
    if c.draw(1):
        return F64_EDGES[c.draw(len(F64_EDGES) - 1)]
    return c.draw(W - 1)


def gen_f64_whole(c):
    """A Float64's bits, often a whole number: small ones, ones near ±2^63 (where Int64(x) stops), and
    halves; otherwise any of gen_f64_bits'."""
    import struct
    k = c.draw(3)
    if k == 0:
        v = float(c.draw(2000) - 1000)
    elif k == 1:
        v = float([2**63, -2**63, 2**63 - 1024, -2**63 + 1024, 2**62, 2**53, 2**53 + 2][c.draw(6)])
    elif k == 2:
        v = (c.draw(2000) - 1000) + 0.5
    else:
        return gen_f64_bits(c)
    return struct.unpack("<Q", struct.pack("<d", v))[0]


def gen_f64_any(c):
    """A Float64's bits: gen_f64's fields (the exponent's edges, subnormals, NaN payloads) or
    gen_f64_bits' edges and any bits."""
    return gen_f64(c) if c.draw(1) else gen_f64_bits(c)


def gen_f64_round(c):
    """A Float64's bits where rounding to a whole number is decided: a whole number, a half, or a step
    either side, at any scale up to 2^54 (halves stop at 2^52, whole steps at 2^53), either sign, and
    zeros' and 0.5's neighbours; otherwise any of gen_f64_any's."""
    import struct
    k = c.draw(3)
    if k == 3:
        return gen_f64_any(c)
    if k == 0:
        v = float(c.draw(1 << c.draw(54))) + [0.0, 0.5, 0.25, 0.75][c.draw(3)]
    elif k == 1:
        v = [0.5, 0.49999999999999994, 0.5000000000000001, 1.5, 2.5, 2.0 ** 52 + 1, 2.0 ** 52 - 0.5,
             2.0 ** 53 - 1, 2.0 ** 53, 5e-324, 2.2250738585072014e-308, 0.0][c.draw(11)]
    else:
        v = float(c.draw(1 << 20)) * 2.0 ** -c.draw(30)
    bits = struct.unpack("<Q", struct.pack("<d", v))[0]
    bits = (bits + [0, 0, 1, -1][c.draw(3)]) % (1 << 63)
    return bits | (c.draw(1) << 63)


def gen_f64_narrow(c):
    """A Float64's bits for narrowing to Float32: near Float32's halfway points, its subnormals, overflow
    (3.4028235677973366e38 and up) and underflow, or NaN payloads with low and high bits; otherwise any
    of gen_f64_any's."""
    import struct
    k = c.draw(3)
    if k == 3:
        return gen_f64_any(c)
    if k == 0:
        # A float with 25 to 30 significant bits, so that some sit on a Float32 halfway point.
        field = [1023 - 149, 1023 - 127, 1023 - 126, 1023, 1023 + 127, 1023 + 128, 1023 - 150][c.draw(6)] + c.draw(4) - 2
        bits = (field << 52) | ((edgy_word(c) % (1 << 30)) << 22)
        bits += [0, 1, -1][c.draw(2)]
    elif k == 1:
        bits = struct.unpack("<Q", struct.pack("<d", [3.4028235677973366e38, 3.4028234663852886e38,
            3.4028235e38, 1.401298464324817e-45, 7.006492321624085e-46, 1.1754943508222875e-38][c.draw(5)]))[0]
        bits += [0, 1, -1][c.draw(2)]
    else:
        bits = (0x7ff << 52) | (c.draw(1) << 51) | (edgy_word(c) % (1 << 51) or 1)
    return (bits % (1 << 63)) | (c.draw(1) << 63)


def gen_f64_fma(c):
    """A Float64's bits for `fma`'s operands: near 1 (so that a product and a third operand cancel
    often), near 2^-511 (so that products are subnormal), near 2^511 (so that they overflow), with edgy
    or any digits and either sign; otherwise any of gen_f64_any's."""
    k = c.draw(3)
    if k == 3:
        return gen_f64_any(c)
    field = [1023, 512, 1534][k] + c.draw(6) - 3
    digits = edgy_word(c) % (1 << 52) if c.draw(1) else c.draw((1 << 52) - 1)
    return (c.draw(1) << 63) | (field << 52) | digits


HASH_SEED = 0xbdd89aa982704029


def gen_hash_seed(c):
    """A seed for `hash(x, h)`: Julia's `HASH_SEED` (so `hash(x)`), 0, or any word."""
    k = c.draw(2)
    return [HASH_SEED, 0][k] if k < 2 else edgy_word(c)


def gen_hash_len(c):
    """A buffer's length for rapidhash: at each of its branches' edges (0-3, 4-7, 8-16, 17-48, past 48 in
    rounds of 48), or up to a few hundred."""
    if c.draw(1):
        return [0, 1, 2, 3, 4, 7, 8, 15, 16, 17, 32, 33, 48, 49, 96, 97, 144, 145][c.draw(17)]
    return c.draw(300)


def gen_sym_name(c):
    """A symbol's name for `hashsym` (#1609), as the natural whose base-255 digits, lowest first, are its
    bytes less one (so no byte is NUL, which a `Symbol` can't hold): empty, ASCII, UTF-8 or any bytes, at
    MurmurHash3's block edges (8, 16 and 32 bytes) or up to a hundred."""
    if c.draw(1):
        n = [0, 1, 2, 7, 8, 9, 15, 16, 17, 23, 24, 25, 31, 32, 33, 48, 64, 65][c.draw(17)]
    else:
        n = c.draw(100)
    kind = c.draw(2)
    bs = []
    while len(bs) < n:
        if kind == 0:
            bs.append(b"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_!"[c.draw(63)])
        elif kind == 1:
            cp = [c.draw(0x7e) + 1, 0x80 + c.draw(0x77f), 0x800 + c.draw(0xd000), 0x10000 + c.draw(0xfffff)][c.draw(3)]
            bs.extend(chr(cp).encode("utf-8", "surrogatepass"))
        else:
            bs.append(c.draw(254) + 1)
    return sum((b - 1) * 255 ** i for i, b in enumerate(bs))


def gen_hash_pow(c):
    """A power of two for `decompose`: where `hash(::Real)` changes path (0, 63, 64, -1074, 1024 - 53, ...),
    small, or up to a few thousand either way."""
    k = c.draw(2)
    if k == 0:
        return [0, 1, -1, 52, 53, 63, 64, 65, -1022, -1023, -1074, -1075, -1076, 970, 971, 972, 1023, 1024][c.draw(17)]
    if k == 1:
        return c.draw(140) - 70
    return c.draw(4000) - 2000


def gen_hash_den(c):
    """A denominator for `decompose`: ±1 (often, as a float's is), 0, a power of two, or any signed integer."""
    k = c.draw(3)
    sign = -1 if c.draw(1) else 1
    if k == 0:
        return sign
    if k == 1:
        return [0, 2, 3, 4, 6, 1 << 64, 3 << 70][c.draw(6)] * sign
    if k == 2:
        return sign << c.draw(130)
    return gen_int(c)


def gen_int_near(c):
    """An Int64 word where floats stop being exact or Int64 ends: small, 2^53 and its neighbours, ±2^62,
    ±2^63 and their neighbours; otherwise any edgy word."""
    k = c.draw(2)
    if k == 0:
        v = c.draw(2000) - 1000
    elif k == 1:
        v = [2**53, 2**53 + 1, 2**53 - 1, -(2**53) - 1, 2**62, -(2**62), 2**63 - 1, -(2**63), -(2**63) + 1][c.draw(8)]
    else:
        return edgy_word(c)
    return v % W


def gen_bfexp(c):
    """A signed power-of-two scale for a BigFloat: small, around a precision's width (where add's
    exact and far paths meet), or near MPFR's exponent range of ±(2^62 - 1)."""
    negative = c.draw(1) == 1
    k = c.draw(3)
    if k == 0:
        n = c.draw(8)
    elif k == 1:
        n = c.draw(700)
    elif k == 2:
        n = (1 << 62) - 400 + c.draw(800)
    else:
        n = c.draw(1 << 63 - 1)
    return -n if negative else n


def gen_str_int(c):
    """`str`'s integer: one of gen_int's, or one in eight of up to 80,000 bits, which fills a mantissa
    past a precision of 2^16 (#1572)."""
    if c.draw(7) == 0:
        negative = c.draw(1) == 1
        n = c.draw((1 << c.draw(80000)) - 1)
        return -n if negative else n
    return gen_int(c)


def gen_str_precision(c):
    """`str`'s precision: one of gen_precision's, or one in eight just past 2^16 (#1572), where `to_text`
    writes the digits exactly or by Ziv's strategy."""
    if c.draw(7) == 0:
        return 65537 + c.draw(8191)
    return gen_precision(c)


def gen_str_exp(c):
    """`str`'s scale: one of gen_bfexp's, or one in four up to ±300,000, past 2^17 at any precision and
    past twice a precision just past 2^16, where `to_text` turns from exact digits to Ziv's (#1572)."""
    if c.draw(3) == 0:
        n = c.draw(300000)
        return -n if c.draw(1) == 1 else n
    return gen_bfexp(c)


def gen_int(c):
    """A signed integer: a sign, then a natural biased to limb edges."""
    negative = c.draw(1) == 1
    n = gen_nat(c)
    return -n if negative else n


EVAL_NAMES = 40


def gen_builtin(c):
    """A builtin of eval's driver, by its index in tools/julia/difftest/eval.jl's NAMES."""
    return c.draw(EVAL_NAMES - 1)


def gen_intrinsic(c):
    """A float intrinsic of eval's driver, by its index in tools/julia/difftest/eval.jl's INTRINSICS."""
    return c.draw(22)


def gen_arity(c):
    """How many arguments a call has: two most often."""
    return [0, 1, 1, 2, 2, 2, 3, 3][c.draw(7)]


def gen_vtag(c):
    """A value's type: an Int64 most often, then a Float64, a Bool, and nothing."""
    return [0, 0, 0, 3, 3, 1, 1, 2][c.draw(7)]


def gen_vword(c):
    """A value's word: small (divisors, shift counts, -1), near an edge, any, or a float's bits (read as
    the float when the tag says so)."""
    if c.draw(4) == 0:
        return gen_f64_print(c)
    k = c.draw(2)
    if k == 0:
        return (c.draw(140) - 70) % W
    if k == 1:
        return gen_int_near(c)
    return edgy_word(c)


def gen_name_text(c):
    """A name's text for Julia's normalization (#527): up to 6 code points, from a pool of what NFC and
    Julia's fold touch (the folded characters, marks of several classes, composites and their parts,
    singletons, exclusions, Hangul), from ranges dense with them, or any scalar value."""
    pool = [0x61, 0x65, 0x75, 0x41, 0x5f, 0x31, 0x25b, 0xb5, 0xb7, 0x387, 0x2212, 0x210f, 0x3b5, 0x3bc, 0x22c5,
            0x301, 0x300, 0x308, 0x304, 0x327, 0x323, 0x31b, 0x345, 0x342, 0x344, 0x340, 0x5b0, 0x5bc, 0x5c1, 0x93c,
            0xe9, 0xc5, 0x212b, 0x2126, 0xf900, 0x1e69, 0x1f00, 0x1fb3, 0x958, 0xf73, 0x1100, 0x1161, 0x11a8,
            0xac00, 0xac01, 0xb3e, 0xb47, 0xb57, 0x3099, 0x304b, 0x1d15e, 0x1d160, 0x2adc, 0x16d67, 0x16d63]
    ranges = [(0x300, 0x36f), (0x1100, 0x11ff), (0xac00, 0xd7a3), (0x1e00, 0x1fff), (0x80, 0x24f), (0x370, 0x3ff),
              (0x590, 0x5ff), (0x900, 0xdff), (0x3040, 0x30ff), (0xf900, 0xfaff), (0x1d100, 0x1d1ff)]
    out = []
    for _ in range(1 + c.draw(5)):
        how = c.draw(3)
        if how <= 1:
            p = pool[c.draw(len(pool) - 1)]
        elif how == 2:
            lo, hi = ranges[c.draw(len(ranges) - 1)]
            p = lo + c.draw(hi - lo)
        else:
            p = c.draw(0x10ffff)
            if 0xd800 <= p <= 0xdfff:
                p = 0x61
        out.append(p)
    return int.from_bytes("".join(map(chr, out)).encode("utf-8"), "big")


def gen_report_text(c):
    """Text for a syntax error's report (#533): lines with errors, tabs, wide or combining characters and
    spaces past ASCII before them, brackets left open over several lines, and errors at the end of the text."""
    pieces = [b"\n", b"\t", b" ", b"x", b"y = ", b"1 2", b"(", b")", b"[", b"]", b"f(a,", b"\n  b c)", b"begin\n", b"end",
              "一二 = ".encode(), "é".encode(), "é".encode(), "β = ".encode(), b"@@", b"\"s", b"'", b"1 +", b"=", b";;", b"\\",
              b"\xff", b"\r\n", b"#c\n", b"if x", b"a.b.", b"::", "😀".encode(), b"\x01", b"  ", b"(1,\n2,\n3,\n4,\n5 6)",
              # Spaces past ASCII, which the marker line keeps as they are (`isspace`, #1758).
              "\u3000".encode(), "\u00a0".encode(), "\u2028".encode(), "\u0301".encode()]
    out = bytearray()
    for _ in range(1 + c.draw(11)):
        out += pieces[c.draw(len(pieces) - 1)]
    return int.from_bytes(bytes(out), "big")


# The `types` oracle's leaves (tools/julia/difftest/types.jl's `LEAVES`), by their bytes, and its
# constructions: a union, tuple or `Vararg` tuple of the last n types (the base plus n), `Type{t}` and
# `Core.TypeEgal{t}` of the last one.
(INT64, INT8, FLOAT64, BOOL, NOTHING, REAL, INTEGER, SIGNED, ANY, BOTTOM, NUMBER, DATATYPE, UNION_T, UNIONALL,
 TYPEEQ, TYPEOFBOTTOM) = range(16)
UNION_OF, TUPLE_OF, VARARG_OF, TYPE_OF, EGAL_OF = 16, 32, 48, 64, 65


class Program(bytes):
    """A program's bytes as an operand, written two hex digits to a byte (`line`), so that a leading zero
    byte stays (#1657): the `types` driver and oracle read it with `hex_bytes`, where a number's hex would
    drop it."""


def gen_type_program(c, ranges=False):
    """A program of type constructions for the `types` driver (#561): leaves (builtins, `Any`,
    `Union{}`, the kinds; with `ranges`, also `UnitRange{Int64}`, `Base`'s, which a union orders first,
    #1377), `Type{t}`, `Core.TypeEgal{t}` (#655), unions of up to 4, tuples of up to 4, and `Vararg`
    tuples; mostly leaves early on."""
    out = bytearray()
    for i in range(1 + c.draw(9)):
        k = c.draw(11)
        if k < 5 or i < 2:
            out.append(UNITRANGE if ranges and c.draw(7) == 0 else c.draw(TYPEOFBOTTOM))
        elif k == 10:
            out.append(TYPE_OF)
        elif k == 11:
            out.append(EGAL_OF)
        elif k < 7:
            out.append(UNION_OF + 1 + c.draw(3))
        elif k < 9:
            out.append(TUPLE_OF + c.draw(4))
        else:
            out.append(VARARG_OF + c.draw(3))
    # End on a construction or two, so that the result is mostly a union or a tuple.
    for _ in range(1 + c.draw(1)):
        out.append([UNION_OF + 2, UNION_OF + 3, TUPLE_OF + 2, VARARG_OF + 1][c.draw(3)])
    return Program(out)


UNITRANGE, BINDER, ABSTRACTVECTOR, SEP = 66, 80, 96, 255


def gen_subenv_program(c):
    """A `subenv` case (#1230): one or two binders with bound codes (mostly none, else `<:Integer` or
    `>:Integer`), a closed left side (mostly a tuple of concrete leaves, `UnitRange{Int64}` among them,
    now and then `Type{}` of one), and an open body shaped like it: each element a binder,
    `Type{binder}`, `Union{binder, leaf}` (#1240), `AbstractVector{binder}`, the left side's own leaf or
    another, any of them sometimes in a union with a leaf either way round (#1231), sometimes with a
    `Vararg` binder tail or an element more or fewer; the left side is sometimes a union of two tuples
    (#1231 layer 2). Each binder appears in the body, though in a union Julia may leave it undetermined
    (`open`)."""
    n = 1 + c.draw(1)
    out = bytearray([n])
    for _ in range(n):
        out.append([0, 0, 0, 1, 2][c.draw(4)])
    left = [INT64, INT8, FLOAT64, BOOL, NOTHING, UNITRANGE, INTEGER, REAL, ANY]
    binder = lambda: BINDER + c.draw(n - 1)
    if c.draw(5) == 0:
        # A bare body has one binder.
        out = bytearray([1, out[1]])
        binder = lambda: BINDER
        x = left[c.draw(len(left) - 1)]
        out += bytes([x, SEP])
        out += bytes([binder()] if c.draw(1) else [binder(), ABSTRACTVECTOR])
        return Program(out)
    m = 1 + c.draw(2)
    xs = [left[c.draw(5) if c.draw(3) else c.draw(len(left) - 1)] for _ in range(m)]
    # Now and then a left element is `Type{x}`, for a body's `Type{binder}` (#1240).
    types = [c.draw(5) == 0 for _ in range(m)]
    out += b"".join(bytes([x, TYPE_OF] if t else [x]) for x, t in zip(xs, types)) + bytes([TUPLE_OF + m])
    # Sometimes a union of two tuples on the left (#1231 layer 2): the search matches each.
    if c.draw(5) == 0:
        ys = [left[c.draw(5) if c.draw(3) else c.draw(len(left) - 1)] for _ in range(m)]
        out += bytes(ys + [TUPLE_OF + m, UNION_OF + 2])
    out.append(SEP)
    om = max(n, min(3, m + [0, 0, 0, 0, 1, -1][c.draw(5)]))
    body = bytearray()
    for i in range(om):
        # The first `n` elements mention each binder once, so none is left undetermined.
        k = c.draw(2) if i < n else c.draw(5)
        b = BINDER + i if i < n else binder()
        el = bytearray()
        if k < 2:
            # Sometimes the binder sits in `Type{}` or a union with a leaf (#1240).
            shape = c.draw(7)
            if shape == 0 or (i < m and types[i] and shape < 4):
                el += bytes([b, TYPE_OF])
            elif shape == 1:
                el += bytes([b, left[c.draw(len(left) - 1)], UNION_OF + 2])
            else:
                el.append(b)
        elif k == 2:
            el += bytes([b, ABSTRACTVECTOR])
        elif k == 3 and i < m:
            el.append(xs[i])
        else:
            el.append(left[c.draw(len(left) - 1)])
        # Sometimes any element is in a union with a leaf, either way round (#1231): the search
        # chooses a member.
        if c.draw(7) == 0:
            other = bytes([left[c.draw(len(left) - 1)]])
            el = (el + other if c.draw(1) else other + el) + bytes([UNION_OF + 2])
        body += el
    if c.draw(4) == 0:
        body.append(binder())
        body.append(VARARG_OF + om)
    else:
        body.append(TUPLE_OF + om)
    out += body
    return Program(out)


# Leaves for `subopen`, and the supertypes a right side may widen each to.
SUBOPEN_LEAVES = [INT64, INTEGER, BOOL, FLOAT64]
SUBOPEN_UP = {INT64: [INT64, INTEGER, REAL, ANY], INTEGER: [INTEGER, REAL, ANY], BOOL: [BOOL, INTEGER, ANY],
              FLOAT64: [FLOAT64, REAL, ANY]}


def subopen_element(c, n, i):
    """A `subopen` side's element as a shape: a binder (`"b"`), a leaf (`"l"`), a union of a binder
    and a leaf (`"u"`), or `AbstractVector{}` of a binder (`"vb"`) or a leaf (`"vl"`). The first `n`
    elements mention each of the `n` binders."""
    b = i if i < n else c.draw(n - 1) if n else None
    x = SUBOPEN_LEAVES[c.draw(len(SUBOPEN_LEAVES) - 1)]
    k = c.draw(5) if b is not None else 1 + c.draw(1) * 3
    return [("b", b, x), ("b", b, x), ("l", b, x), ("u", b, x), ("vb", b, x), ("vl", b, x)][k] if b is not None \
        else [("l", b, x), ("vl", b, x)][k // 4]


def subopen_bytes(el):
    k, b, x = el
    return {"b": [BINDER + (b or 0)], "l": [x], "u": [BINDER + (b or 0), x, UNION_OF + 2],
            "vb": [BINDER + (b or 0), ABSTRACTVECTOR], "vl": [x, ABSTRACTVECTOR]}[k]


def subopen_widen(c, el, nb):
    """A right element over a left one, mostly one that holds it: a leaf widened, a binder as one of
    the right's binders or `Any`, an invariant part as it is or over a right binder; now and then any."""
    k, b, x = el
    rb = c.draw(nb - 1) if nb else None
    if c.draw(5) == 0:
        return subopen_element(c, nb, nb)
    if k == "l":
        up = SUBOPEN_UP[x]
        return ("l", None, up[c.draw(len(up) - 1)]) if rb is None or c.draw(2) else ("b", rb, x)
    if k in ("b", "u"):
        if rb is not None and c.draw(2):
            return ("b", rb, x) if k == "b" or c.draw(1) else ("u", rb, x)
        return ("l", None, ANY)
    if k == "vl":
        return ("vl", None, x) if rb is None or c.draw(1) else ("vb", rb, x)
    return ("vb", rb, x) if rb is not None else ("vl", None, INT64)


def gen_subopen_program(c):
    """A `subopen` case (#1385): a left side with 1 or 2 ∀ binders (bound codes none, `<:Integer`,
    `>:Integer`, `Int64<:T<:Int64`), 255, and a right side with 0 to 2 binders. Each side is a tuple
    of 1 to 3 elements, or now and then a bare `AbstractVector{}`; the right side's elements mostly
    widen the left's (`subopen_widen`), so that `a <: b` holds about as often as not."""
    na, nb = 1 + c.draw(1), c.draw(2)
    m = max(na, 1 + c.draw(2))
    codes = lambda n: [[0, 0, 1, 2, 3][c.draw(4)] for _ in range(n)]
    left = [subopen_element(c, na, i) for i in range(m)]
    right = [subopen_widen(c, el, nb) for el in left]
    # The right side mentions each of its binders.
    for i in range(nb):
        if not any(r[1] == i and r[0] in ("b", "u", "vb") for r in right):
            right.append(("b", i, INT64))
    if len(right) > 4:
        right = right[:4]
    out = bytearray([na] + codes(na))
    if c.draw(7) == 0:
        out += bytes([BINDER, ABSTRACTVECTOR])
    else:
        out += b"".join(bytes(subopen_bytes(el)) for el in left) + bytes([TUPLE_OF + m])
    out += bytes([SEP, nb] + [[0, 0, 0, 0, 1, 3][c.draw(5)] for _ in range(nb)])
    out += b"".join(bytes(subopen_bytes(el)) for el in right) + bytes([TUPLE_OF + len(right)])
    return Program(out)


# `gnorm`'s `where Tk` step (111 + k), and its leaves: concrete, abstract, `Any`, now and then `Union{}`.
WHERE_OF = 112
GNORM_LEAVES = [INT64, INT8, INTEGER, REAL, ANY, BOOL, SIGNED, UNITRANGE]


def gnorm_term(c, scope, fresh, depth):
    """A `gnorm` term over the variables in `scope`, as program bytes that push one type. `fresh` is the
    list of variables made so far: a `where` makes the next (up to 3), and its body mentions it."""
    k = c.draw(11) if depth < 3 else c.draw(3)
    if k < 3 and scope:
        return bytes([BINDER + scope[c.draw(len(scope) - 1)]])
    if k < 4 or (k < 3 and not scope):
        return bytes([GNORM_LEAVES[c.draw(len(GNORM_LEAVES) - 1)] if c.draw(15) else BOTTOM])
    if k < 6 and len(fresh) < 3:
        v = len(fresh)
        fresh.append(v)
        inner = scope + [v]
        # The body mentions its variable: as an element beside others, or alone under a constructor.
        m = c.draw(2)
        shape = c.draw(4)
        parts = [bytes([BINDER + v])] + [gnorm_term(c, inner, fresh, depth + 1) for _ in range(m)]
        if c.draw(1):
            parts = parts[::-1]
        if shape == 0 and m:
            body = b"".join(parts) + bytes([UNION_OF + m + 1])
        elif shape == 1 and m:
            body = b"".join(parts) + bytes([VARARG_OF + m])
        elif shape == 2:
            body = parts[0] + bytes([[ABSTRACTVECTOR, TYPE_OF][c.draw(1)]])
        else:
            body = b"".join(parts) + bytes([TUPLE_OF + m + 1])
        return body + bytes([WHERE_OF + v])
    if k == 6:
        return gnorm_term(c, scope, fresh, depth + 1) + bytes([TYPE_OF])
    if k == 7:
        return gnorm_term(c, scope, fresh, depth + 1) + bytes([ABSTRACTVECTOR])
    if k == 8:
        return gnorm_term(c, scope, fresh, depth + 1) + gnorm_term(c, scope, fresh, depth + 1) + bytes([UNION_OF + 2])
    m = c.draw(2)
    return b"".join(gnorm_term(c, scope, fresh, depth + 1) for _ in range(m + 1)) + bytes([VARARG_OF + m if k == 11 else TUPLE_OF + m + 1])


def gen_gnorm_program(c):
    """A `gnorm` case (#1370): up to 3 variables `T1`… with bound codes (none, `<:Integer`, `>:Integer`,
    `Int64<:T<:Int64`, `<:Int64`, `<:Union{}`, `<:` the one before), each made by a `where` around a
    body that mentions it (`gnorm_term`), and the whole applied, mostly as a tuple's element, so that
    Julia normalizes it (#1228): `Tuple{p}`, `Tuple{p, leaf}`, `Tuple{Vararg{p}}`, `AbstractVector{p}`,
    `Union{p, leaf}`, `Type{p}`, or `p` itself."""
    fresh = []
    t = c.draw(8)
    body = gnorm_term(c, [], fresh, 0)
    if not fresh:
        fresh.append(0)
        body = body + bytes([BINDER]) + bytes([TUPLE_OF + 2, WHERE_OF])
    leaf = bytes([GNORM_LEAVES[c.draw(len(GNORM_LEAVES) - 1)]])
    top = [bytes([TUPLE_OF + 1]), bytes([TUPLE_OF + 1]), bytes([TUPLE_OF + 1]), leaf + bytes([TUPLE_OF + 2]),
           bytes([VARARG_OF]), bytes([ABSTRACTVECTOR]), leaf + bytes([UNION_OF + 2]), bytes([TYPE_OF]), b""][t]
    codes = [[0, 0, 1, 2, 3, 4, 4, 5, 6, 6][c.draw(9)] for _ in fresh]
    return Program(bytes([len(fresh)] + codes) + body + top)


# Inner binders in an open program (#1518): open one with a bound code, the innermost open one, close it.
INNER_OPEN, INNER_VAR, INNER_CLOSE = 112, 79, 127


def subinner_left(c, n, i):
    """A `subinner` left element as a shape: an inner ∀ (`"i"`, mostly `Int64<:U<:Int64`, code 3) under
    `AbstractVector{}` (`"iv"`), under two (`"ivv"`), in a tuple (`"it"`) or bare (`"iu"`); else a leaf
    (`"l"`), `AbstractVector{}` of one (`"vl"`), or one of the `n` outer binders (`"b"`), which need not
    be mentioned."""
    x = SUBOPEN_LEAVES[c.draw(len(SUBOPEN_LEAVES) - 1)]
    code = [3, 3, 3, 0, 1, 2][c.draw(5)]
    shapes = ["iv", "iv", "ivv", "ivv", "it", "iu", "l", "vl", "b", "iv"]
    return (shapes[c.draw(len(shapes) - 1)], c.draw(n - 1), x, code)


def subinner_bytes(el):
    k, b, x, code = el
    i = [INNER_OPEN + code]
    return {"b": [BINDER + (b or 0)], "l": [x], "vl": [x, ABSTRACTVECTOR],
            "iv": i + [INNER_VAR, ABSTRACTVECTOR, INNER_CLOSE], "ivv": i + [INNER_VAR, ABSTRACTVECTOR, INNER_CLOSE, ABSTRACTVECTOR],
            "it": i + [INNER_VAR, TUPLE_OF + 1, INNER_CLOSE], "iu": i + [INNER_VAR, INNER_CLOSE],
            "sv": [BINDER + (b or 0), ABSTRACTVECTOR], "svv": [BINDER + (b or 0), ABSTRACTVECTOR, ABSTRACTVECTOR],
            "st": [BINDER + (b or 0), TUPLE_OF + 1], "vvl": [x, ABSTRACTVECTOR, ABSTRACTVECTOR], "tl": [x, TUPLE_OF + 1]}[k]


def subinner_right(c, el, rb):
    """A right element over a left one: mostly the same shape with right binder `rb` where the inner ∀
    was (an ∃ binder outside an inner ∀, Julia's `depth0`), or, with `rb` none, `Int64` or another leaf
    there; now and then `Any` or an inner ∀ on the right too."""
    k, b, x, code = el
    y = [INT64, INT64, x, SUBOPEN_LEAVES[c.draw(len(SUBOPEN_LEAVES) - 1)]][c.draw(3)]
    if rb is None and c.draw(9) == 0:
        return ("l", None, ANY, 0)
    if rb is None and c.draw(9) == 0:
        return ("iv", None, x, [0, 3][c.draw(1)])
    if k in ("iv", "vl"):
        return ("sv", rb, x, 0) if rb is not None else ("vl", None, y, 0)
    if k == "ivv":
        return ("svv", rb, x, 0) if rb is not None else ("vvl", None, y, 0)
    if k == "it":
        return ("st", rb, x, 0) if rb is not None else ("tl", None, [y, INTEGER, ANY][c.draw(2)], 0)
    if k in ("iu", "l"):
        return ("b", rb, x, 0) if rb is not None else ("l", None, [y, INTEGER, REAL, ANY][c.draw(3)], 0)
    return ("b", rb, x, 0) if rb is not None else ("l", None, ANY, 0)


def gen_subinner_program(c):
    """A `subinner` case (#1518, the `subopen` op on other programs): a left side with 1 or 2 outer
    binders (a program can't start with a zero byte) whose tuple of 1 to 3 elements holds inner ∀s
    (`subinner_left`), mostly with bounds that are one type, under `AbstractVector{}` (invariant) or in
    a tuple (covariant); and a right side shaped like it (`subinner_right`), each element over a binder
    of its own (up to 2) or none, so that the ∃ binders sit outside the inner ∀s, where Julia's `depth0`
    rule decides, and `a <: b` holds about as often as not."""
    na = 1 + c.draw(1)
    m = 1 + c.draw(2)
    left = [subinner_left(c, na, i) for i in range(m)]
    right = []
    nb = 0
    for el in left:
        rb = None
        if nb < 2 and c.draw(2) > 0:
            # A binder already used, now and then, for a diagonal or a shared ∃ binder.
            rb = c.draw(nb - 1) if nb and c.draw(3) == 0 else nb
            nb = max(nb, rb + 1)
        right.append(subinner_right(c, el, rb))
    out = bytearray([na] + [[0, 0, 1, 3][c.draw(3)] for _ in range(na)])
    if m == 1 and c.draw(3) == 0:
        out += bytes(subinner_bytes(left[0]))
        rest = bytes(subinner_bytes(right[0]))
    else:
        out += b"".join(bytes(subinner_bytes(el)) for el in left) + bytes([TUPLE_OF + m])
        rest = b"".join(bytes(subinner_bytes(el)) for el in right) + bytes([TUPLE_OF + m])
    out += bytes([SEP, nb] + [[0, 0, 0, 1, 3][c.draw(4)] for _ in range(nb)]) + rest
    return Program(out)


# Bound codes for a binder whose upper bound is a union of arms (#1518), and the arms.
ARM_CODES = {4: [INT64, FLOAT64], 5: [DATATYPE, UNIONALL], 6: [INT64, BOOL, FLOAT64]}


def gen_subarm_program(c):
    """A `subarm` case (#1518, the `subopen` op on other programs), aimed at Julia's ∀ arm split: a left
    binder `T1` whose upper bound is a union of arms (mostly `Union{Int64,Float64}`, now and then the
    kinds, which mustn't split, or three arms), sometimes a second binder; a body of 1 to 3 elements,
    mostly `T1` twice or more (diagonal), else a leaf or `AbstractVector{T1}` (invariant); and a right
    side: the union of the body with each arm for `T1`, mostly in full, sometimes with an arm dropped or
    mixed (`Tuple{Int64,Float64}`), or a tuple of the arms' union, `Tuple{S,S} where S`, or `Real`s."""
    code = [4, 4, 4, 6, 5][c.draw(4)]
    arms = ARM_CODES[code]
    na = 1 + (c.draw(3) == 0)
    m = 1 + c.draw(2)
    kinds = [["t", "t", "t", "t", "l", "v"][c.draw(5)] for _ in range(m)]
    if c.draw(4) > 0 and kinds.count("t") < 2:
        kinds[:2] = ["t", "t"] if m > 1 else ["t"]
    leaf = [INT64, INTEGER, NOTHING][c.draw(2)]
    wrap = m > 1 or c.draw(1) == 1

    def body(x, alt=None):
        out, seen = [], 0
        for k in kinds:
            if k == "t":
                seen += 1
                out += [alt if (alt is not None and seen == 2) else x]
            elif k == "l":
                out += [leaf]
            else:
                out += [x, ABSTRACTVECTOR]
        return out + ([TUPLE_OF + m] if wrap else [])

    left = body(BINDER)
    out = bytearray([na, code] + ([[0, 4][c.draw(1)]] if na == 2 else [])) + bytes(left)
    nb, codes = 0, []
    r = c.draw(9)
    if r < 6:
        picks = list(arms)
        if c.draw(1):
            picks.reverse()
        if r == 4 and len(picks) > 1:
            picks.pop(c.draw(len(picks) - 1))
        rest = b"".join(bytes(body(a, arms[0] if r == 5 and a != arms[0] else None)) for a in picks)
        if len(picks) > 1:
            rest += bytes([UNION_OF + len(picks)])
    elif r == 6:
        u = bytes(arms) + bytes([UNION_OF + len(arms)])
        rest = b"".join(u if k == "t" else bytes([leaf]) if k == "l" else u + bytes([ABSTRACTVECTOR]) for k in kinds)
        rest += bytes([TUPLE_OF + m] if wrap else [])
    elif r == 7:
        nb, codes = 1, [0]
        rest = bytes(body(BINDER))
    else:
        rest = bytes(body([REAL, ANY][c.draw(1)]))
    out += bytes([SEP, nb] + codes) + rest
    return Program(out)


# Leaves for specificity, most telling first: the numeric tower, `Any`, then the kinds and the rest.
MS_LEAVES = [INT64, INTEGER, REAL, ANY, SIGNED, FLOAT64, INT8, DATATYPE, UNION_T, TYPEOFBOTTOM, TYPEEQ, UNIONALL,
             BOOL, NOTHING, NUMBER, BOTTOM]


def ms_tree(c, d, egal=False):
    """A type for `ms` as a tree: a leaf, `Type{t}`, a union of 2 to 4 (the most the drivers' union op
    takes), a tuple of up to 3, a `Vararg` tuple of up to 2 fixed elements and its rest, or, with
    `egal`, `Core.TypeEgal{t}` (#655)."""
    k = c.draw(8 if egal else 7) if d > 0 else 0
    if k <= 2:
        return ("leaf", MS_LEAVES[c.draw(len(MS_LEAVES) - 1)])
    if k == 3:
        return ("type", ms_tree(c, d - 1, egal))
    if k == 4:
        return ("union", [ms_tree(c, d - 1, egal) for _ in range(2 + c.draw(2))])
    if k == 5:
        return ("tuple", [ms_tree(c, d - 1, egal) for _ in range(c.draw(3))])
    if k == 8:
        return ("egal", ms_tree(c, d - 1, egal))
    return ("va", [ms_tree(c, d - 1, egal) for _ in range(c.draw(2))], ms_tree(c, d - 1, egal))


def ms_mutate(c, t):
    """A type near `t`: a leaf swapped, a union or tuple member added or dropped, a `Vararg` added or
    dropped, or the same done one level down."""
    kind = t[0]
    if kind == "leaf":
        return ("leaf", MS_LEAVES[c.draw(len(MS_LEAVES) - 1)])
    if kind in ("type", "egal"):
        return (kind, ms_mutate(c, t[1])) if c.draw(1) == 0 else ms_tree(c, 1)
    xs = list(t[1])
    k = c.draw(3)
    if k == 0 and xs:
        i = c.draw(len(xs) - 1)
        xs[i] = ms_mutate(c, xs[i])
    elif k == 1:
        xs.append(ms_tree(c, 1))
    elif k == 2 and len(xs) > (2 if kind == "union" else 0):
        xs.pop(c.draw(len(xs) - 1))
    if kind == "union":
        return ("union", xs)
    if kind == "tuple":
        return ("va", xs, ms_tree(c, 1)) if k == 3 else ("tuple", xs)
    return ("tuple", xs) if k == 3 else ("va", xs, ms_mutate(c, t[2]) if k == 0 and not t[1] else t[2])


def ms_emit(t, out):
    kind = t[0]
    if kind == "leaf":
        out.append(t[1])
    elif kind == "type":
        ms_emit(t[1], out)
        out.append(TYPE_OF)
    elif kind == "egal":
        ms_emit(t[1], out)
        out.append(EGAL_OF)
    elif kind == "union":
        for x in t[1]:
            ms_emit(x, out)
        out.append(UNION_OF + len(t[1]))
    elif kind == "tuple":
        for x in t[1]:
            ms_emit(x, out)
        out.append(TUPLE_OF + len(t[1]))
    else:
        for x in t[1]:
            ms_emit(x, out)
        ms_emit(t[2], out)
        out.append(VARARG_OF + len(t[1]))


def gen_ms_program(c):
    """Two types for `ms` (#638), the second most often a mutation of the first, so that both are
    often ordered: `Any` first, then the two."""
    a = ms_tree(c, 3, egal=True)
    b = ms_mutate(c, a) if c.draw(2) > 0 else ms_tree(c, 3, egal=True)
    out = bytearray([ANY])
    ms_emit(a, out)
    ms_emit(b, out)
    return Program(out)


# Concrete argument types for a call: `Int64`, `Int8`, `Float64`, `Bool`, `Nothing`. What each leaf
# admits of them.
CALL_LEAVES = [INT64, INT8, FLOAT64, BOOL, NOTHING]
ADMITS = {INT64: [INT64], INT8: [INT8], FLOAT64: [FLOAT64], BOOL: [BOOL], NOTHING: [NOTHING],
          REAL: [INT64, INT8, FLOAT64, BOOL], INTEGER: [INT64, INT8, BOOL], SIGNED: [INT64, INT8],
          ANY: [INT64, INT8, FLOAT64, BOOL, NOTHING], NUMBER: [INT64, INT8, FLOAT64, BOOL]}
# Types passed as values (#655): the argument's type is `Core.TypeEgal{T}` (the driver's op 65), which
# `Type{T}`, `DataType` (for these, all datatypes), `Any` and `Type` admit.
TYPE_ARGS = [INT64, INT8, FLOAT64, BOOL, NOTHING, INTEGER, ANY, DATATYPE]


def type_arg(c):
    """A type value's argument type: a leaf, then `Core.TypeEgal{…}` of it."""
    return [TYPE_ARGS[c.draw(len(TYPE_ARGS) - 1)], EGAL_OF]


def call_elem(c, t):
    """An argument type, as bytes, that `t` admits when one can be read off it (a concrete type, or a
    type value for `Type{T}`, `DataType` and now and then `Any`); else any."""
    if t[0] == "leaf" and t[1] == DATATYPE:
        return type_arg(c)
    if t[0] == "leaf" and t[1] in ADMITS:
        if t[1] == ANY and c.draw(3) == 0:
            return type_arg(c)
        xs = ADMITS[t[1]]
        return [xs[c.draw(len(xs) - 1)]]
    if t[0] == "type" and t[1][0] == "leaf" and t[1][1] in TYPE_ARGS:
        return [t[1][1], EGAL_OF]
    if t[0] == "union":
        return call_elem(c, t[1][c.draw(len(t[1]) - 1)])
    return type_arg(c) if c.draw(4) == 0 else [CALL_LEAVES[c.draw(len(CALL_LEAVES) - 1)]]


def no_bottom(t):
    """`t` with each `Union{}` leaf made `Any`, so that no tuple in it holds `Union{}`."""
    if t[0] == "leaf":
        return ("leaf", ANY) if t[1] == BOTTOM else t
    if t[0] in ("type", "egal"):
        return t
    if t[0] == "va":
        return ("va", [no_bottom(x) for x in t[1]], no_bottom(t[2]))
    return (t[0], [no_bottom(x) for x in t[1]])


def sig_elem(c, d):
    """A signature's element: as `ms_tree`, but never holding `Union{}` where a tuple can't."""
    return no_bottom(ms_tree(c, d))


def sig_tree(c):
    """A method's signature: a tuple of up to 3 elements, or up to 2 and a `Vararg`."""
    if c.draw(2) < 2:
        return ("tuple", [sig_elem(c, 1) for _ in range(c.draw(3))])
    return ("va", [sig_elem(c, 1) for _ in range(c.draw(2))], sig_elem(c, 1))


def gen_dispatch_program(c):
    """A table of 1 to 4 signatures, later ones often a mutation of an earlier one (or the same, a
    redefinition), and a call (#640). The call's arguments are, most often, read off a signature, so
    that it applies: an element's admitted concrete type, or a type value (`Core.TypeEgal{T}`, #655)
    for `Type{T}`, `DataType` and now and then `Any`, and up to 2 more for a `Vararg`."""
    n = 1 + c.draw(3)
    sigs = []
    if c.draw(3) == 0:
        # `(x, y)` and `(y, x)` from the numeric tower, called with `Int64`s and `Int8`s, which both
        # admit: ambiguous, unless one pair is more specific.
        tower = [0, 7, 6, 5, 10, 8]
        x, y = tower[c.draw(5)], tower[c.draw(5)]
        sigs = [("tuple", [("leaf", x), ("leaf", y)]), ("tuple", [("leaf", y), ("leaf", x)])]
        n = max(n, 2)
    for _ in range(n - len(sigs)):
        k = c.draw(4)
        if sigs and k == 0:
            s = ms_mutate(c, sigs[c.draw(len(sigs) - 1)]) if c.draw(2) > 0 else sigs[c.draw(len(sigs) - 1)]
        elif sigs and k == 1 and sigs[-1][0] == "tuple":
            s = ("tuple", list(reversed(sigs[-1][1])))  # `(x, y)` then `(y, x)`: ambiguous between them
        else:
            s = sig_tree(c)
        sigs.append(s)
    if len(sigs) >= 2 and sigs[0][0] == "tuple" and len(sigs[0][1]) == 2 and sigs[1] == ("tuple", list(reversed(sigs[0][1]))) and c.draw(1) == 0:
        elems = [[[0, 1][c.draw(1)]], [[0, 1][c.draw(1)]]]
    elif c.draw(4) > 0:
        s = sigs[c.draw(len(sigs) - 1)]
        elems = [call_elem(c, e) for e in s[1]]
        if s[0] == "va":
            elems += [call_elem(c, s[2]) for _ in range(c.draw(2))]
    else:
        elems = [[CALL_LEAVES[c.draw(len(CALL_LEAVES) - 1)]] for _ in range(c.draw(3))]
    elems = elems[:4]  # the tuple op takes at most 4
    out = bytearray([n])
    for s in sigs:
        ms_emit(s, out)
    for e in elems:
        out += bytes(e)
    out.append(32 + len(elems))
    return Program(out)


def gen_value_program(c):
    """A value for `typeof` (#652): leaves (`1`, `1.0`, `true`, `nothing`, `1:3`, five types) and tuples of up
    to 4, nested, starting with a leaf (byte 0, `1`, among them: a `Program` keeps it, #1657)."""
    out = bytearray([c.draw(9)])
    for _ in range(c.draw(10)):
        out.append(c.draw(9) if c.draw(2) > 0 else 32 + c.draw(4))
    return Program(out)


def gen_path_text(c):
    """A path's text for Julia's `abspath` (#487): up to 12 bytes, dense in what `normpath` treats
    specially (`/`, `.`, `..`, empty segments), with short names."""
    pieces = [b"/", b"/", b".", b"..", b"a", b"b", b"ab", b"/./", b"/../", b"//", b".a", b"a.", b"..."]
    out = bytearray()
    for _ in range(c.draw(6)):
        out += pieces[c.draw(len(pieces) - 1)]
    return int.from_bytes(bytes(out[:12]), "big")


def gen_program_text(c):
    """A program for a syntax error's whole report (#533): as gen_report_text's pieces, but never a
    closing bracket first (Julia 1.14.0-rc1 crashes on one, #537) and no bare `\\`, a Base name that verne
    refuses before it reaches the error. One known difference is left out: a closed string that a `'`
    could follow (ADR 0001 case 0002, #47: Julia's lexer swallows what follows `"…"'`, which verne
    fixes). `;;` and `; k = ` make `parameters`, which Julia's tree moves, so they decide which error node
    it lifts (#569)."""
    pieces = [b"\n", b"\t", b" ", b"x = 1\n", b"y = ", b"1 2", b"(", b")", b"[", b"]", b"g(1,", b"\n  2 3)", b"begin\n", b"end",
              "一二 = ".encode(), "é = 2\n".encode(), "β = ".encode(), b"@@", b"\"s", b"'", b"1 +", b"=",
              b"\r\n", b"#c\n", b"if true", b"::", "😀".encode(), b"  ", b"(1,\n2,\n3 4)", b"function f(\n", b"z = [1 2;\n3 4 5\n", b"let\n",
              b";;", b"; k = "]
    out = bytearray()
    for _ in range(1 + c.draw(11)):
        out += pieces[c.draw(len(pieces) - 1)]
    if out[:1] in (b")", b"]"):
        out = b"\n" + out
    return int.from_bytes(bytes(out), "big")


GENERATORS = {"text": gen_text, "signedtext": gen_signed_text, "int": gen_int, "nat": gen_nat, "word": gen_word, "codepoint": gen_codepoint, "shift": gen_shift, "exponent": gen_exponent, "base": gen_base, "f64any": gen_f64_any, "f64round": gen_f64_round, "f64narrow": gen_f64_narrow, "f64fma": gen_f64_fma, "intrinsic": gen_intrinsic,
              "precision": gen_precision, "mode": gen_mode, "bfmode": gen_bfmode, "bfexp": gen_bfexp, "f64": gen_f64, "decexp": gen_decexp, "bigdecexp": gen_bigdecexp, "strint": gen_str_int, "strprecision": gen_str_precision, "strexp": gen_str_exp, "floattext": gen_float_text,
              "floatlit": gen_float_literal, "esctext": gen_escape_text, "charlit": gen_char_literal,
              "chartext": gen_char_text, "invalidtext": gen_invalid_text,
              "source": gen_source_text, "intlit": gen_int_literal, "anytext": gen_any_text, "m4expr": gen_m4_expr, "m5prog": gen_m5_program, "defprog": gen_def_program, "astprog": gen_ast_program, "argsprog": gen_args_program, "callprog": gen_call_program, "nameprog": gen_name_program, "genprog": gen_gen_program, "nametext": gen_name_text, "reporttext": gen_report_text, "programtext": gen_program_text, "pathtext": gen_path_text, "typeprog": gen_type_program, "rangeprog": lambda c: gen_type_program(c, ranges=True), "subenvprog": gen_subenv_program, "subopenprog": gen_subopen_program, "subinnerprog": gen_subinner_program, "subarmprog": gen_subarm_program, "msprog": gen_ms_program, "dispatchprog": gen_dispatch_program, "valueprog": gen_value_program, "scopeknown": gen_scope_known, "scopetle": gen_scope_tle, "shiftcount": gen_shift_count, "fixkind": gen_fix_kind, "fixword": gen_fix_word, "fixcount": gen_fix_count, "f64bits": gen_f64_bits, "f64whole": gen_f64_whole, "intnear": gen_int_near, "rationum": gen_ratio_num, "f64print": gen_f64_print, "ratioden": gen_ratio_den, "gnormprog": gen_gnorm_program, "hseed": gen_hash_seed, "hlen": gen_hash_len, "hpow": gen_hash_pow, "hden": gen_hash_den, "symname": gen_sym_name,
              "m4prog": gen_m4_program, "m5run": gen_m5_run_program, "defrun": gen_def_run_program, "typerun": gen_type_run_program, "lowerrun": gen_lower_run_program, "builtin": gen_builtin, "arity": gen_arity, "vtag": gen_vtag, "vword": gen_vword}


def size(n):
    return n.bit_length()


# ---- Crates

CRATES = {
    "bigfloat": {
        "driver": "//tests/drivers/bigfloat:bigfloat_driver_unproved",
        "binary": "bazel-bin/tests/drivers/bigfloat/bigfloat_driver_unproved",
        "ops": {
            "frombig": ["int", "precision", "bfmode"],
            "mul": ["int", "precision", "int", "precision", "precision", "bfmode"],
            "ldexp": ["int", "precision", "bfexp", "precision", "bfmode"],
            "add": ["int", "precision", "bfexp", "int", "precision", "bfexp", "precision", "bfmode"],
            "sub": ["int", "precision", "bfexp", "int", "precision", "bfexp", "precision", "bfmode"],
            "div": ["int", "precision", "bfexp", "int", "precision", "bfexp", "precision", "bfmode"],
            "sqrt": ["int", "precision", "bfexp", "precision", "bfmode"],
            "fromf64": ["f64", "precision", "bfmode"],
            "dec": ["int", "decexp", "precision", "bfmode"],
            "decz": ["int", "bigdecexp", "precision", "bfmode"],
            "parse": ["floattext", "precision", "bfmode"],
            "sci": ["int", "precision", "bfexp", "precision"],
            "str": ["strint", "strprecision", "strexp"],
            "toint": ["int", "precision", "bfexp", "bfmode"],
            "tointf": ["f64", "precision", "bfmode"],
            "cmp": ["int", "precision", "bfexp", "int", "precision", "bfexp"],
            "cmpf": ["f64", "precision", "f64", "precision"],
            "tof64": ["int", "precision", "bfexp", "bfmode"],
            "fma": ["int", "precision", "bfexp", "int", "precision", "bfexp", "int", "precision", "bfexp", "precision", "bfmode"],
        },
    },
    "syntax": {
        "driver": f"//{crate_path('syntax')}/driver:syntax_driver_unproved",
        "binary": f"bazel-bin/{crate_path('syntax')}/driver/syntax_driver_unproved",
        "ops": {
            "float": ["floatlit"],
            "unescape": ["esctext"],
            "strlit": ["esctext"],
            "rawstr": ["esctext"],
            "rawcmd": ["esctext"],
            "charlit": ["charlit"],
            "reprchar": ["chartext"],
            "reprinvalid": ["invalidtext"],
            "validate": ["source"],
            "int": ["intlit"],
            "scaled": ["floatlit"],
            "wellformed": ["anytext"],
            "aligned": ["anytext"],
        },
    },
    "ast": {
        "driver": f"//{crate_path('ast')}/driver:ast_driver_unproved",
        "binary": f"bazel-bin/{crate_path('ast')}/driver/ast_driver_unproved",
        "ops": {
            "expr": ["astprog"],
            "symbol": ["nametext"],
        },
    },
    "cli": {
        "driver": f"//{crate_path('cli')}/driver:cli_driver_unproved",
        "binary": f"bazel-bin/{crate_path('cli')}/driver/cli_driver_unproved",
        "ops": {
            "showerror": ["reporttext"],
            "showerrorany": ["source"],
            "stderr": ["programtext"],
            "abspath": ["pathtext", "pathtext"],
        },
    },
    "types": {
        "driver": f"//{crate_path('types')}/driver:types_driver_unproved",
        "binary": f"bazel-bin/{crate_path('types')}/driver/types_driver_unproved",
        "ops": {
            "normal": ["rangeprog"],
            "idem": ["rangeprog"],
            "sub": ["rangeprog"],
            "meet": ["msprog"],
            "ms": ["msprog"],
            "dispatch": ["dispatchprog"],
            "typeof": ["valueprog"],
            "flags": ["rangeprog"],
            "thash": ["rangeprog"],
            "layout": ["typeprog"],
            "subenv": ["subenvprog"],
            "subopen": ["subopenprog"],
            "gnorm": ["gnormprog"],
            "subinner": ["subinnerprog"],
            "subarm": ["subarmprog"],
        },
    },
    "lower": {
        "driver": f"//{crate_path('lower')}/driver:lower_driver_unproved",
        "binary": f"bazel-bin/{crate_path('lower')}/driver/lower_driver_unproved",
        "ops": {
            "scopes": ["scopeknown", "scopetle"],
            "run": ["lowerrun"],
            # The same programs run by the machine (#921): the other evaluator, which agrees.
            "mrun": ["lowerrun"],
            "types": ["typerun"],
        },
    },
    "eval": {
        "driver": f"//{crate_path('eval')}/driver:eval_driver_unproved",
        "binary": f"bazel-bin/{crate_path('eval')}/driver/eval_driver_unproved",
        "ops": {
            "call": ["builtin", "arity", "vtag", "vword", "vtag", "vword", "vtag", "vword"],
            "run": ["m4prog"],
            "floatlit": ["floatlit"],
            "intr": ["intrinsic", "f64any", "f64any", "f64any"],
        },
    },
    "base": {
        "driver": f"//{crate_path('base')}/driver:base_driver_unproved",
        "binary": f"bazel-bin/{crate_path('base')}/driver/base_driver_unproved",
        "ops": {
            "fshort": ["f64bits", "word"],
            "printi": ["intnear", "word"],
            "printf": ["f64print", "word"],
            "printb": ["word", "word"],
            "printn": ["word", "word"],
            "frem": ["f64print", "f64print"],
            "frint": ["f64round", "word"],
            "fsqrt": ["f64any", "word"],
            "fabs": ["f64any", "word"],
            "fceil": ["f64round", "word"],
            "ffloor": ["f64round", "word"],
            "ftrunc": ["f64round", "word"],
            "fcopysign": ["f64any", "f64any"],
            "fptosi": ["f64whole", "word"],
            "fptrunc": ["f64narrow", "word"],
            "toword": ["f64any", "word"],
            "ofword": ["word", "word"],
            "ffma": ["f64fma", "f64fma", "f64fma"],
            "fmuladd": ["f64fma", "f64fma", "f64fma"],
            "ftwomul": ["f64fma", "f64fma"],
            "havefma": ["word", "word"],
            "fround": ["f64print", "word"],
            "iltf": ["intnear", "f64whole"],
            "flti": ["f64whole", "intnear"],
            "ieqf": ["intnear", "f64whole"],
            "feq": ["f64bits", "f64bits"],
            "flt": ["f64bits", "f64bits"],
            "fle": ["f64bits", "f64bits"],
            "itof": ["word", "word"],
            "ftoi": ["f64whole", "word"],
            "fadd": ["f64bits", "f64bits"],
            "fsub": ["f64bits", "f64bits"],
            "fmul": ["f64bits", "f64bits"],
            "fdiv": ["f64bits", "f64bits"],
            "fneg": ["f64bits", "f64bits"],
            "iadd": ["word", "word"],
            "isub": ["word", "word"],
            "imul": ["word", "word"],
            "ineg": ["word", "word"],
            "inot": ["word", "word"],
            "iand": ["word", "word"],
            "ior": ["word", "word"],
            "ixor": ["word", "word"],
            "idiv": ["word", "word"],
            "irem": ["word", "word"],
            "imod": ["word", "word"],
            "ifld": ["word", "word"],
            "icld": ["word", "word"],
            "ipow": ["word", "shiftcount"],
            "bpow": ["word", "shiftcount"],
            "powmsg": ["word", "shiftcount"],
            "ilt": ["word", "word"],
            "hashu": ["word", "hseed"],
            "hashi": ["intnear", "hseed"],
            "hashb": ["word", "hseed"],
            "hashint": ["int", "hseed"],
            "hashbytes": ["hlen", "nat", "hseed"],
            "hashf": ["f64whole", "hseed"],
            "decf": ["f64bits", "word"],
            "hashdec": ["f64whole", "hseed"],
            "hashrat": ["int", "nat", "hseed"],
            "hashreal": ["int", "hpow", "hden", "hseed"],
            "hashbf": ["int", "hpow", "hseed"],
            "hashsym": ["symname", "hseed"],
            "ishl": ["word", "shiftcount"],
            "isshr": ["word", "shiftcount"],
            "iushr": ["word", "shiftcount"],
            "xadd": ["fixkind", "fixword", "fixword", "fixcount"],
            "xsub": ["fixkind", "fixword", "fixword", "fixcount"],
            "xmul": ["fixkind", "fixword", "fixword", "fixcount"],
            "xneg": ["fixkind", "fixword", "fixword", "fixcount"],
            "xand": ["fixkind", "fixword", "fixword", "fixcount"],
            "xor": ["fixkind", "fixword", "fixword", "fixcount"],
            "xxor": ["fixkind", "fixword", "fixword", "fixcount"],
            "xnot": ["fixkind", "fixword", "fixword", "fixcount"],
            "xdiv": ["fixkind", "fixword", "fixword", "fixcount"],
            "xrem": ["fixkind", "fixword", "fixword", "fixcount"],
            "xmod": ["fixkind", "fixword", "fixword", "fixcount"],
            "xfld": ["fixkind", "fixword", "fixword", "fixcount"],
            "xcld": ["fixkind", "fixword", "fixword", "fixcount"],
            "xlt": ["fixkind", "fixword", "fixword", "fixcount"],
            "xeq": ["fixkind", "fixword", "fixword", "fixcount"],
            "xshl": ["fixkind", "fixword", "fixword", "fixcount"],
            "xshr": ["fixkind", "fixword", "fixword", "fixcount"],
            "xushr": ["fixkind", "fixword", "fixword", "fixcount"],
            "xprint": ["fixkind", "fixword", "fixword", "fixcount"],
            "xshow": ["fixkind", "fixword", "fixword", "fixcount"],
            "xconv": ["fixkind", "fixkind", "fixword"],
            "xwrap": ["fixkind", "fixkind", "fixword"],
        },
    },
    "bigint": {
        "driver": "//tests/drivers/bigint:bigint_driver_unproved",
        "binary": "bazel-bin/tests/drivers/bigint/bigint_driver_unproved",
        "ops": {
            "add": ["int", "int"],
            "sub": ["int", "int"],
            "mul": ["int", "int"],
            "neg": ["int"],
            "div": ["int", "int"],
            "rem": ["int", "int"],
            "fld": ["int", "int"],
            "mod": ["int", "int"],
            "cld": ["int", "int"],
            "pow": ["int", "exponent"],
            "gcd": ["int", "int"],
            "and": ["int", "int"],
            "or": ["int", "int"],
            "xor": ["int", "int"],
            "not": ["int"],
            "totext": ["int", "base"],
            "tof64": ["int"],
            "truncf64": ["word"],
            "floorf64": ["word"],
            "ceilf64": ["word"],
            "exactf64": ["word"],
            "roundf64": ["word"],
            "fromtext": ["signedtext", "base"],
            "toi64": ["int"],
            "tou64": ["int"],
            "toi128": ["int"],
            "tou128": ["int"],
            "shl": ["int", "shift"],
            "shr": ["int", "shift"],
            "lt": ["int", "int"],
            "eq": ["int", "int"],
        },
        "same": {"sub", "lt", "eq", "add", "div", "rem", "fld", "mod", "cld", "gcd", "and", "or", "xor"},
    },
    "nat": {
        "driver": "//tests/drivers/nat:nat_driver_unproved",
        "binary": "bazel-bin/tests/drivers/nat/nat_driver_unproved",
        "ops": {
            "add": ["nat", "nat"],
            "sub": ["nat", "nat"],
            "mul": ["nat", "nat"],
            "mulsmall": ["nat", "word", "word"],
            "lt": ["nat", "nat"],
            "eq": ["nat", "nat"],
            "and": ["nat", "nat"],
            "or": ["nat", "nat"],
            "xor": ["nat", "nat"],
            "andnot": ["nat", "nat"],
            "bitlen": ["nat"],
            "tz": ["nat"],
            "popcount": ["nat"],
            "isqrt": ["nat"],
            "testbit": ["nat", "shift"],
            "shl": ["nat", "shift"],
            "lowbits": ["nat", "shift"],
            "setbit": ["nat", "shift"],
            "shr": ["nat", "shift"],
            "round": ["nat", "precision", "mode"],
            "todigits": ["nat", "base"],
            "fromdigits": ["nat", "word"],
            "fromtext": ["text", "base"],
            "tof64": ["nat"],
            "ratiof64": ["rationum", "ratioden"],
            "pow": ["nat", "exponent"],
            "gcd": ["nat", "nat"],
            "div": ["nat", "nat"],
            "rem": ["nat", "nat"],
            "divsmall": ["nat", "word"],
            "remsmall": ["nat", "word"],
        },
        # Operations whose second operand is worth making equal to the first now and then.
        "same": {"sub", "lt", "eq", "and", "or", "xor", "andnot", "div", "rem", "gcd"},
    },
    # Each of unicode's functions on one code point (#1452). tools/shell/unicode_check.sh compares them on
    # every code point, by the driver's `runs`.
    "unicode": {
        "driver": "//tests/drivers/unicode:unicode_driver_unproved",
        "binary": "bazel-bin/tests/drivers/unicode/unicode_driver_unproved",
        "ops": {name: ["codepoint"] for name in
                ["isprint", "category", "isspace", "isletter", "isnumeric", "ispunct", "isassigned", "textwidth"]},
    },
}


def make_case(spec, ops, c):
    """The case that choices `c` make: an operation and its operands."""
    op = ops[c.draw(len(ops) - 1)]
    kinds = spec["ops"][op]
    args = [GENERATORS[kinds[0]](c)]
    if len(kinds) == 2 and op in spec.get("same", ()) and c.draw(4) == 4:
        args.append(args[0])
    else:
        args += [GENERATORS[kind](c) for kind in kinds[1:]]
    return (op, args)


def line(op, args):
    return " ".join([op] + [a.hex() if isinstance(a, bytes) else format(a, "x") for a in args])


def show_stream(stream):
    return " ".join(format(v, "x") for v in stream)


# ---- Running

def run_driver(crate, lines):
    """The driver's answers, CHUNK cases to a process. A chunk that takes longer than CHUNK_PATIENCE is
    rerun case by case, each given CASE_PATIENCE, and a case that still doesn't finish is answered
    TOO_SLOW (#622): one slow case costs a minute or so, and can't stall the run."""
    binary = ROOT / CRATES[crate]["binary"]

    def run(chunk, limit):
        try:
            done = subprocess.run([str(binary)], input="\n".join(chunk) + "\n", capture_output=True, text=True,
                                  timeout=limit)
        except subprocess.TimeoutExpired:
            return None
        if done.returncode != 0:
            sys.exit(f"error: the driver exited with {done.returncode}: {done.stderr[-2000:]}")
        return done.stdout.splitlines()

    out = []
    for at in range(0, len(lines), CHUNK):
        chunk = lines[at:at + CHUNK]
        got = run(chunk, CHUNK_PATIENCE[0])
        if got is None:
            got = []
            for text in chunk:
                one = run([text], CASE_PATIENCE[0])
                got += [TOO_SLOW] if one is None else one
        out += got
    return out


# The answer for a case the driver didn't finish in time, and the limits in seconds (lists, so that
# --timeout and --case-timeout can set them).
TOO_SLOW = "(too slow)"
CHUNK = 200
CHUNK_PATIENCE = [60.0]
CASE_PATIENCE = [10.0]


ORACLES = {}


def run_julia(crate, lines):
    """Julia's answers, from one process per crate that serves the whole run."""
    if crate not in ORACLES:
        oracle = ROOT / "tools/julia/difftest/oracle.jl"
        table = ROOT / f"tools/julia/difftest/{crate}.jl"
        ORACLES[crate] = subprocess.Popen(julia_command(str(oracle), str(table)),
                                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    julia = ORACLES[crate]

    def feed():
        julia.stdin.write("\n".join(lines + ["end"]) + "\n")
        julia.stdin.flush()

    # Written from another thread, so that a large batch can't fill both pipes at once.
    writer = threading.Thread(target=feed)
    writer.start()
    out = []
    # Julia has no fuel: a case that never ends (a generator's bug, as a loop whose bound an `||` takes
    # away) would hang the run. A watchdog stops Julia when one case takes longer than JULIA_PATIENCE.
    progress = [time.monotonic()]
    hung = []

    done = []

    def watch():
        while julia.poll() is None and not hung and not done:
            if time.monotonic() - progress[0] > JULIA_PATIENCE:
                hung.append(len(out))
                julia.kill()
                return
            time.sleep(1)

    threading.Thread(target=watch, daemon=True).start()
    while True:
        answer = julia.stdout.readline()
        progress[0] = time.monotonic()
        if not answer:
            if hung:
                sys.exit(f"error: julia took over {JULIA_PATIENCE} s on case {hung[0]}, which may never end:\n"
                         f"  {lines[hung[0]]}")
            sys.exit("error: julia stopped before it answered")
        answer = answer.rstrip("\n")
        if answer == "end":
            done.append(True)
            writer.join()
            return out
        out.append(answer)


def compare(crate, cases):
    """For each case, None if the driver and Julia agree, or else both answers. A driver's `refused` agrees
    with any answer: verne refusing what it doesn't support is never a wrong answer (#5). So does a program
    of an operation in `MAY_REFUSE` that stops at `Unsupported`, if what it printed first is what Julia did.
    Julia's `open` agrees with any answer too: it marks a question Julia leaves undetermined, as a static
    parameter its method matching doesn't fix (#1230), where any answer verne proves is right."""
    lines = [line(op, args) for op, args in cases]
    if not lines:
        return []
    got, want = run_driver(crate, lines), run_julia(crate, lines)
    if len(got) != len(lines) or len(want) != len(lines):
        sys.exit(f"error: {len(lines)} cases gave {len(got)} answers from the driver and {len(want)} from Julia")
    for text, g, w in zip(lines, got, want):
        if g == "unknown" or w == "unknown":
            side = "the driver" if g == "unknown" else "Julia"
            sys.exit(f"error: {side} doesn't know the operation in `{text}`: the operation tables are out of step")
    no = [g == "refused" or (op in MAY_REFUSE and stopped(g, w)) for (op, _), g, w in zip(cases, got, want)]
    REFUSED[0] += sum(no)
    verdicts = [None if g == w or n or w == "open" else (g, w) for g, w, n in zip(got, want, no)]
    if TALLY[0] is not None:
        for (op, args), w, n, v in zip(cases, want, no, verdicts):
            tally_case(TALLY[0], op, w, n, v)
            if n:
                TALLY[0][op].setdefault("cases", []).append((w, args))
    return verdicts


# Counts by operation for `--tally` (#1679), while it is on: None when off.
TALLY = [None]


def tally_case(tally, op, want, refused, verdict):
    """Count one case in `tally` under its operation: agreeing, too slow, differing, or refused, and a
    refusal also by Julia's answer (its first word, cut to 16 characters)."""
    counts = tally.setdefault(op, {"agree": 0, "differ": 0, "slow": 0, "refused": {}})
    if refused:
        word = (want.split() or [""])[0][:16]
        counts["refused"][word] = counts["refused"].get(word, 0) + 1
    elif verdict is None:
        counts["agree"] += 1
    elif slow(verdict):
        counts["slow"] += 1
    else:
        counts["differ"] += 1


def show_tally(tally):
    """`--tally`'s lines: each operation's counts, and what Julia said where the driver refused."""
    out = []
    for op in sorted(tally):
        c = tally[op]
        refused = sum(c["refused"].values())
        total = c["agree"] + c["differ"] + c["slow"] + refused
        julia = ", ".join(f"{w} {k}" for w, k in sorted(c["refused"].items(), key=lambda wk: (-wk[1], wk[0])))
        out.append(f"  {op} {total}: {c['agree']} agree, {c['differ']} differ"
                   + (f", {c['slow']} too slow" if c["slow"] else "")
                   + f", {refused} refused" + (f" (Julia: {julia})" if julia else ""))
    return out


def show_refusals(tally, word):
    """`--refusals`' lines: each refused case whose Julia answer starts with `word` (`all` for any), by
    operation, decoded by `DECODERS` where the operation has one, else as its operation line."""
    out = []
    for op in sorted(tally):
        for want, args in tally[op].get("cases", []):
            first = (want.split() or [""])[0]
            if word != "all" and first != word:
                continue
            decode = DECODERS.get(op)
            out.append(f"  {op} (Julia: {want[:40]}): " + (decode(args) if decode else line(op, args)))
    return out


# ---- Decoders, for `--refusals`: a case's operands as the oracle reads them, written in Julia's syntax
# without its normalization, so a refusal's shape shows (#1788).

# `types.jl`'s leaves and bound codes, by the same numbers.
OPEN_LEAVES = ["Int64", "Int8", "Float64", "Bool", "Nothing", "Real", "Integer", "Signed", "Any", "Union{}",
               "Number", "DataType", "Union", "UnionAll", "Core.TypeEq", "Core.TypeofBottom"]
OPEN_BOUNDS = {1: "<:Integer", 2: ">:Integer", 3: "==Int64", 4: "<:Union{Int64, Float64}",
               5: "<:Union{DataType, UnionAll}", 6: "<:Union{Int64, Bool, Float64}"}


def oracle_bytes(args):
    """The operand's bytes as `types.jl`'s `prog_bytes` reads its hex: an odd count read as if led by 0."""
    h = line("", args).split()[0] if args else ""
    return bytes.fromhex("0" + h if len(h) % 2 else h)


def show_open_body(bs, names):
    """`types.jl`'s `open_body`, writing what it builds: `names` for the run's binders; None where the
    oracle reads no type."""
    os_, inner = [], []
    for b in bs:
        kind, m = b // 16, b % 16
        if b < 16:
            os_.append(OPEN_LEAVES[b])
        elif b == 66:
            os_.append("UnitRange{Int64}")
        elif 80 <= b < 80 + len(names):
            os_.append(names[b - 80])
        elif 112 <= b <= 118:
            inner.append((f"U{len(inner) + 1}", OPEN_BOUNDS.get(b - 112, "")))
        elif b == 79:
            if inner:
                os_.append(inner[-1][0])
        elif b == 127:
            if inner and os_:
                v, bound = inner.pop()
                os_.append(f"({os_.pop()} where {v}{bound})")
        elif b in (96, 64):
            if not os_:
                return None
            os_.append(("AbstractVector{%s}" if b == 96 else "Type{%s}") % os_.pop())
        elif kind == 1 and 2 <= m <= 4:
            if len(os_) >= m:
                xs = os_[-m:]
                del os_[-m:]
                os_.append("Union{" + ", ".join(xs) + "}")
        elif kind == 2 and m <= 4:
            if len(os_) >= m:
                xs = os_[len(os_) - m:]
                del os_[len(os_) - m:]
                os_.append("Tuple{" + ", ".join(xs) + "}")
        elif kind == 3 and m <= 3:
            if len(os_) >= m + 1:
                xs = os_[len(os_) - m - 1:]
                del os_[len(os_) - m - 1:]
                os_.append("Tuple{" + ", ".join(xs[:m] + [f"Vararg{{{xs[-1]}}}"]) + "}")
    return None if not os_ or inner else os_[-1]


def show_open_side(bs, lo):
    """`types.jl`'s `open_side`: a count of binders (`lo` to 2), their bound codes, and a body."""
    if not bs or not lo <= bs[0] <= 2 or len(bs) < 1 + bs[0]:
        return None
    n = bs[0]
    names = [f"T{k + 1}" for k in range(n)]
    body = show_open_body(bs[1 + n:], names)
    if body is None:
        return None
    wheres = "".join(f" where {names[k]}{OPEN_BOUNDS.get(bs[1 + k], '')}" for k in reversed(range(n)))
    return body + wheres


def show_subopen(args):
    """A `subopen`, `subinner` or `subarm` case: `left <: right`, as `types.jl`'s `subopen_of` reads it."""
    bs = oracle_bytes(args)
    if 0xff not in bs:
        return "error: no 255 between the sides"
    sep = bs.index(0xff)
    a, b = show_open_side(bs[:sep], 1), show_open_side(bs[sep + 1:], 0)
    return f"{a or 'error'}  <:  {b or 'error'}"


DECODERS = {"subopen": show_subopen, "subinner": show_subopen, "subarm": show_subopen}


# The operations whose programs may use what verne doesn't support: `types`, which calls types (#1052).
MAY_REFUSE = {"types"}


def stopped(got, want):
    """Whether a run's answer, its outcome and what it printed in hex, is a refusal after the start of
    Julia's output."""
    outcome, _, out = got.partition(" ")
    return outcome == "Unsupported" and want.partition(" ")[2].startswith(out)


def slow(verdict):
    """Whether a verdict is the driver's running out of time, not a different answer."""
    return verdict is not None and verdict[0] == TOO_SLOW


# How many answers were `refused`, for the summary.
REFUSED = [0]


# ---- Shrinking on the stream

def simpler(a, b):
    """Whether stream `a` is simpler than `b`: shorter, or as long and smaller where they first differ."""
    return (len(a), a) < (len(b), b)


def candidates(stream):
    """Streams a little simpler than `stream`: runs of choices deleted, and single choices made smaller,
    with or without the choices after them."""
    out = []
    for run in (8, 4, 2, 1):
        for at in range(len(stream) - run + 1):
            out.append(stream[:at] + stream[at + run:])
    for at, v in enumerate(stream):
        for smaller in (0, 1, v >> 32, v >> 8, v >> 1, v - 1, v & (v - 1)):
            if 0 <= smaller < v:
                # A smaller choice often makes the next ones mean something else (an edge value in place
                # of a word drawn at random), so also try it with them deleted.
                for drop in (0, 1, 2):
                    out.append(stream[:at] + [smaller] + stream[at + 1 + drop:])
    return list(dict.fromkeys(tuple(s) for s in out))


def shrink(make, fails, stream, rounds=200):
    """The simplest failing stream that greedy steps reach from `stream`. `make` turns a stream into a
    case and the stream it really used, and `fails` says which of a list of cases fail. Each round
    tries every candidate in one batch, so a round is one run of the driver and one of the oracle."""
    for _ in range(rounds):
        tried = [make(list(s)) for s in candidates(stream)]
        verdicts = fails([case for case, _ in tried])
        better = [used for (_, used), bad in zip(tried, verdicts) if bad and simpler(used, stream)]
        if not better:
            break
        stream = min(better, key=lambda s: (len(s), s))
    return stream


# ---- The command

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("crate", choices=sorted(CRATES))
    ap.add_argument("--fuzz", type=int, default=1000, help="how many cases to generate")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--only", nargs="*", help="only these operations")
    ap.add_argument("--replay", help="run one case from its stream of choices, in hex")
    ap.add_argument("--save", action="store_true", help="keep shrunk failures as regressions")
    ap.add_argument("--no-build", action="store_true", help="use the driver as it was last built")
    ap.add_argument("--timeout", type=float, default=CHUNK_PATIENCE[0],
                    help=f"seconds for the driver on {CHUNK} cases, before they are rerun one by one")
    ap.add_argument("--case-timeout", type=float, default=CASE_PATIENCE[0],
                    help="seconds for the driver on one case, past which it is reported too slow")
    ap.add_argument("--tally", action="store_true",
                    help="count the generated cases' answers by operation, refusals by Julia's answer")
    ap.add_argument("--refusals", metavar="WORD",
                    help="with the tally, list the refused cases where Julia's answer starts with WORD (all: any)")
    args = ap.parse_args()
    CHUNK_PATIENCE[0], CASE_PATIENCE[0] = args.timeout, args.case_timeout
    spec = CRATES[args.crate]
    ops = args.only or sorted(spec["ops"])

    if not args.no_build:
        built = subprocess.run(["bazel", "build", spec["driver"]], cwd=ROOT, capture_output=True, text=True)
        if built.returncode != 0:
            sys.exit(f"error: building {spec['driver']} failed:\n{built.stderr[-3000:]}")

    def make(stream):
        c = Choices(given=stream)
        case = make_case(spec, ops, c)
        return case, c.made

    def fails(cases):
        # Shrinking a difference keeps to differences: a candidate that is merely slow isn't one.
        return [v is not None and not slow(v) for v in compare(args.crate, cases)]

    if args.replay is not None:
        case, used = make([int(w, 16) for w in args.replay.split()])
        verdict = compare(args.crate, [case])[0]
        print(f"  {line(*case)}\n    stream: {show_stream(used)}")
        if verdict:
            print(f"    driver: {verdict[0]}\n    julia:  {verdict[1]}")
            return 1
        print("    agree")
        return 0

    regressions = ROOT / f"tests/difftest/{args.crate}/regressions.txt"
    old = []
    if regressions.exists():
        for text in regressions.read_text().splitlines():
            words = text.split("#", 1)[0].split()
            if words:
                old.append((words[0], [int(w, 16) for w in words[1:]]))

    rng = random.Random(args.seed)
    new = []
    for _ in range(args.fuzz):
        c = Choices(rng=rng)
        new.append((make_case(spec, ops, c), c.made))

    verdicts = compare(args.crate, old)
    if args.tally or args.refusals:
        TALLY[0] = {}
    verdicts += compare(args.crate, [case for case, _ in new])
    tally, TALLY[0] = TALLY[0], None
    slow_cases = [(case, None) for case, v in zip(old, verdicts[:len(old)]) if slow(v)]
    slow_cases += [(case, stream) for (case, stream), v in zip(new, verdicts[len(old):]) if slow(v)]
    bad_old = [(case, v) for case, v in zip(old, verdicts[:len(old)]) if v and not slow(v)]
    bad_new = [(stream, v) for (_, stream), v in zip(new, verdicts[len(old):]) if v and not slow(v)]
    total = len(old) + len(new)
    print(f"{args.crate}: {len(old)} regressions and {len(new)} generated cases (seed {args.seed}): "
          f"{total - len(bad_old) - len(bad_new) - len(slow_cases)} agree, {len(bad_old) + len(bad_new)} differ"
          + (f", {len(slow_cases)} too slow (over {args.case_timeout:g} s)" if slow_cases else "")
          + (f" ({REFUSED[0]} of those agreeing refused)" if REFUSED[0] else ""))
    if tally is not None:
        print("tally of the generated cases, by operation:")
        print("\n".join(show_tally(tally)))
        if args.refusals:
            print(f"refused cases, Julia: {args.refusals}:")
            print("\n".join(show_refusals(tally, args.refusals)))
    # A slow case is reported as it is: shrinking it would run many more slow candidates (#622).
    for case, stream in slow_cases[:5]:
        print(f"  too slow: {line(*case)}" + (f"\n    stream: {show_stream(stream)}" if stream else ""))
        if args.save and stream:
            regressions.parent.mkdir(parents=True, exist_ok=True)
            with regressions.open("a") as f:
                f.write(f"{line(*case)}  # seed {args.seed}, too slow\n")
    for case, (g, w) in bad_old[:5]:
        print(f"  regression {line(*case)}\n    driver: {g}\n    julia:  {w}")
    seen = set()
    for stream, _ in bad_new[:5]:
        small = shrink(make, fails, stream)
        case, used = make(small)
        text = line(*case)
        if text in seen:
            continue
        seen.add(text)
        g, w = compare(args.crate, [case])[0]
        print(f"  {text}\n    stream: {show_stream(used)}\n    driver: {g}\n    julia:  {w}")
        if args.save:
            regressions.parent.mkdir(parents=True, exist_ok=True)
            with regressions.open("a") as f:
                f.write(f"{text}  # seed {args.seed}\n")
    return 1 if bad_old or bad_new or slow_cases else 0


if __name__ == "__main__":
    sys.exit(main())
