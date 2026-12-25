"""nat's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from difftest_gens.common import *  # noqa: F401,F403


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


def gen_mode(c):
    return c.draw(3)


GENERATORS = {
    "text": gen_text,
    "mode": gen_mode,
    "rationum": gen_ratio_num,
    "ratioden": gen_ratio_den,
}

CRATE = {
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
}
