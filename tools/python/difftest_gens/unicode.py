"""unicode's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from difftest_gens.common import *  # noqa: F401,F403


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


GENERATORS = {
    "codepoint": gen_codepoint,
}

CRATE = {
    "driver": "//tests/drivers/unicode:unicode_driver_unproved",
    "binary": "bazel-bin/tests/drivers/unicode/unicode_driver_unproved",
    "ops": {name: ["codepoint"] for name in
            ["isprint", "category", "isspace", "isletter", "isnumeric", "ispunct", "isassigned", "textwidth"]},
}
