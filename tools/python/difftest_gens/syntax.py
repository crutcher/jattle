"""syntax's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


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


GENERATORS = {
    "esctext": gen_escape_text,
    "charlit": gen_char_literal,
    "chartext": gen_char_text,
    "invalidtext": gen_invalid_text,
    "intlit": gen_int_literal,
    "anytext": gen_any_text,
}

CRATE = {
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
}
