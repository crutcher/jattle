"""base's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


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


def gen_int_kind(c):
    """A type's code in base's `y…` operations (#1645, layer 3): the ten fixed-width types, then 10 for `Bool`."""
    return c.draw(10)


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


def gen_tuple_len(c):
    """A tuple's length for `hashtup`, `hashset` and `hashdict` (#2040): empty, short, around 32 (where
    Julia's tuple hash loops, tuple.jl:609), or up to 40."""
    if c.draw(1):
        return [0, 1, 2, 3, 31, 32, 33, 40][c.draw(7)]
    return c.draw(40)


def gen_limbs(c):
    """Forty words, the lowest first, each an edge value about half the time (so keys repeat)."""
    return sum(edgy_word(c) << (64 * k) for k in range(40))


def gen_char_word(c):
    """A `Char`'s word for `hashchar`: a valid UTF-8 encoding, left-aligned as Julia lays it out, or any
    32 bits (an invalid one)."""
    if c.draw(1):
        return c.draw((1 << 32) - 1)
    cp = [c.draw(0x7f), 0x80 + c.draw(0x77f), 0x800 + c.draw(0xd000), 0x10000 + c.draw(0xfffff)][c.draw(3)]
    bs = chr(cp).encode("utf-8", "surrogatepass")
    return int.from_bytes(bs + bytes(4 - len(bs)), "big")


GENERATORS = {
    "f64round": gen_f64_round,
    "f64narrow": gen_f64_narrow,
    "f64fma": gen_f64_fma,
    "shiftcount": gen_shift_count,
    "fixkind": gen_fix_kind,
    "fixword": gen_fix_word,
    "fixcount": gen_fix_count,
    "f64bits": gen_f64_bits,
    "f64whole": gen_f64_whole,
    "intnear": gen_int_near,
    "f64print": gen_f64_print,
    "hseed": gen_hash_seed,
    "hlen": gen_hash_len,
    "hpow": gen_hash_pow,
    "hden": gen_hash_den,
    "symname": gen_sym_name,
    "tuplen": gen_tuple_len,
    "limbs": gen_limbs,
    "charword": gen_char_word,
    "intkind": gen_int_kind,
}

CRATE = {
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
        "hashchar": ["charword", "hseed"],
        "hashstr": ["hlen", "nat", "hseed"],
        "hashtup": ["tuplen", "limbs", "hseed"],
        "hashpair": ["intnear", "f64bits", "hseed"],
        "hashset": ["tuplen", "limbs", "hseed"],
        "hashdict": ["tuplen", "limbs", "hseed"],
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
        "yadd": ["intkind", "fixword", "intkind", "fixword"],
        "ysub": ["intkind", "fixword", "intkind", "fixword"],
        "ymul": ["intkind", "fixword", "intkind", "fixword"],
        "yand": ["intkind", "fixword", "intkind", "fixword"],
        "yor": ["intkind", "fixword", "intkind", "fixword"],
        "yxor": ["intkind", "fixword", "intkind", "fixword"],
        "ydiv": ["intkind", "fixword", "intkind", "fixword"],
        "yrem": ["intkind", "fixword", "intkind", "fixword"],
        "yfld": ["intkind", "fixword", "intkind", "fixword"],
        "ycld": ["intkind", "fixword", "intkind", "fixword"],
        "ymod": ["intkind", "fixword", "intkind", "fixword"],
        "ylt": ["intkind", "fixword", "intkind", "fixword"],
        "yeq": ["intkind", "fixword", "intkind", "fixword"],
        "yshl": ["intkind", "fixword", "intkind", "fixword"],
        "yshr": ["intkind", "fixword", "intkind", "fixword"],
        "yushr": ["intkind", "fixword", "intkind", "fixword"],
    },
}
