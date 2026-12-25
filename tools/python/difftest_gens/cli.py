"""cli's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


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


GENERATORS = {
    "reporttext": gen_report_text,
    "programtext": gen_program_text,
    "pathtext": gen_path_text,
}

CRATE = {
    "driver": f"//{crate_path('cli')}/driver:cli_driver_unproved",
    "binary": f"bazel-bin/{crate_path('cli')}/driver/cli_driver_unproved",
    "ops": {
        "showerror": ["reporttext"],
        "showerrorany": ["source"],
        "stderr": ["programtext"],
        "abspath": ["pathtext", "pathtext"],
    },
}
