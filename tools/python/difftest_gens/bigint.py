"""bigint's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from difftest_gens.common import *  # noqa: F401,F403


def gen_signed_text(c):
    """Text as gen_text makes it, after a `-`, a `+` or neither."""
    sign = [b"", b"-", b"+"][c.draw(2)]
    digits = gen_text(c)
    return int.from_bytes(sign + digits.to_bytes((digits.bit_length() + 7) // 8, "big"), "big")


GENERATORS = {
    "signedtext": gen_signed_text,
}

CRATE = {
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
}
