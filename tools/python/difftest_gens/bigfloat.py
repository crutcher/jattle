"""bigfloat's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from difftest_gens.common import *  # noqa: F401,F403


def gen_bfmode(c):
    """One of Julia's five rounding modes for BigFloat."""
    return c.draw(4)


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


GENERATORS = {
    "bfmode": gen_bfmode,
    "bfexp": gen_bfexp,
    "f64": gen_f64,
    "decexp": gen_decexp,
    "bigdecexp": gen_bigdecexp,
    "strint": gen_str_int,
    "strprecision": gen_str_precision,
    "strexp": gen_str_exp,
    "floattext": gen_float_text,
}

CRATE = {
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
}
