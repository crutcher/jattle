"""ast's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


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


def line(op, args):
    return " ".join([op] + [a.hex() if isinstance(a, bytes) else format(a, "x") for a in args])


GENERATORS = {
    "astprog": gen_ast_program,
    "nametext": gen_name_text,
}

CRATE = {
    "driver": f"//{crate_path('ast')}/driver:ast_driver_unproved",
    "binary": f"bazel-bin/{crate_path('ast')}/driver/ast_driver_unproved",
    "ops": {
        "expr": ["astprog"],
        "symbol": ["nametext"],
    },
}
