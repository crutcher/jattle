"""eval's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from toolkit import ROOT
from jtree import atom, template
from difftest_gens.common import *  # noqa: F401,F403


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


def _eval_names():
    """How many names eval's driver calls: builtins.tsv's rows flagged `fuzz` (#1766)."""
    table = (ROOT / crate_path("eval") / "builtins.tsv").read_text(encoding="utf-8").splitlines()[1:]
    return sum(1 for fields in (t.split("\t") for t in table if t) if len(fields) == 8 and "fuzz" in fields[7].split(","))


EVAL_NAMES = _eval_names()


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
    """A value's type: an Int64 most often, then a Float64, a Bool, an integer of another width (4 to 12:
    `UInt8`, `Int8`, `UInt16`, `Int16`, `UInt32`, `Int32`, `UInt64`, `Int128`, `UInt128`, #1645),
    nothing, and a kind that is no number (13 to 18, #2057: a symbol, a type, a tuple, a range, a struct's
    instance, a function)."""
    t = [0, 0, 0, 3, 3, 1, 1, 2, 4, 4, 13, 13][c.draw(11)]
    if t == 13:
        return 13 + c.draw(5)
    return 4 + c.draw(8) if t == 4 else t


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


# A division focus (#2166): one call in three is of a dividing or ordering builtin, most often of two
# integers of other widths and opposite signedness, with small words, half of them negative. `/` of such a
# pair was wrong for months: each field drawn on its own met one about once in 12,000 cases. The focus is
# kept on the choices `c`, so a case is still a function of its stream.
DIVIDING = [34, 34, 34, 34, 34, 3, 5, 7, 8, 9, 20]
SIGNED_TAGS = [5, 7, 9, 11]
UNSIGNED_TAGS = [4, 6, 8, 10, 12]


def gen_call_builtin(c):
    """A builtin for a call: `gen_builtin`'s, or one call in three a dividing one (`/` most often, then `÷`,
    `%`, `mod`, `fld`, `cld` and `<`), which sets the focus."""
    c.focus = c.draw(2) == 0
    c.tags = []
    return DIVIDING[c.draw(len(DIVIDING) - 1)] if c.focus else gen_builtin(c)


def gen_call_arity(c):
    """A call's arity: `gen_arity`'s, or under the focus two, three times in four."""
    if getattr(c, "focus", False) and c.draw(3) != 0:
        return 2
    return gen_arity(c)


def gen_call_vtag(c):
    """A value's type in a call: `gen_vtag`'s, or under the focus, three times in four, an integer of another
    width: the first of either signedness, each later one of the signedness the one before lacks."""
    tags = getattr(c, "tags", [])
    if getattr(c, "focus", False) and c.draw(3) != 0:
        signed = tags[-1] in UNSIGNED_TAGS if tags and tags[-1] >= 4 else c.draw(1) == 0
        pool = SIGNED_TAGS if signed else UNSIGNED_TAGS
        t = pool[c.draw(len(pool) - 1)]
    else:
        t = gen_vtag(c)
    tags.append(t)
    c.tags = tags
    return t


def gen_call_vword(c):
    """A value's word in a call: `gen_vword`'s, or under the focus, three times in four, a small one, from
    -70 to 70."""
    if getattr(c, "focus", False) and c.draw(3) != 0:
        return (c.draw(140) - 70) % W
    return gen_vword(c)


# The string builtins (#2120): their count in tools/julia/difftest/eval.jl's STR_NAMES, and the driver's
# `str_name`. To be ported to TypeScript with the other eval generators (#1989).
STR_NAMES = 41


def gen_str_name(c):
    """A string builtin of eval's driver, by its index in eval.jl's STR_NAMES."""
    return c.draw(STR_NAMES - 1)


def gen_str_arity(c):
    """How many arguments a string call has: one or two most often."""
    return [1, 1, 2, 2, 2, 3, 0][c.draw(6)]


# The pieces strings are made of. Each is one character as Julia's `iterate` groups bytes: ASCII (letters, a
# space, the escapes `show` writes, a zero byte), two-, three- and four-byte characters, and bad UTF-8 (a lone
# continuation byte, a lead cut short, an overlong form, a surrogate, past U+10FFFF, 0xff), and the letters and
# digits that follow a backslash in an escape (`unescape_string`); and white space for `strip` (#2199): `\r`,
# U+00A0, U+0085, U+2028, U+3000, U+200B (not white space) and an overlong U+0020 of three bytes (white space).
STR_PIECES = [b"a", b"b", b"Z", b" ", b"\n", b"\t", b'"', b"\\", b"$", b"\x00", "\u00e9".encode(), "\u2200".encode(),
              "\U0001f600".encode(), b"\x80", b"\xbf", b"\xc3", b"\xe2\x88", b"\xf0\x9f\x98", b"\xc0\x80",
              b"\xed\xa0\x80", b"\xf4\x90\x80\x80", b"\xff", b"x", b"u", b"U", b"7", b"f", b"0",
              b"\r", "\u00a0".encode(), "\u0085".encode(), "\u2028".encode(), "\u3000".encode(), "\u200b".encode(),
              b"\xe0\x80\xa0"]


def gen_str_bytes(c):
    """A string's bytes: up to eight of `STR_PIECES`, most often two or fewer, so that searches (`occursin`,
    `startswith`) find a match often enough."""
    out = bytearray()
    for _ in range([0, 1, 1, 1, 2, 2, 3, 5, 8][c.draw(8)]):
        out += STR_PIECES[c.draw(len(STR_PIECES) - 1)]
    return bytes(out)


def gen_str_arg(c):
    """A string call's argument, as the driver's `str_arg` reads it: a kind digit, then its payload. A
    `String` most often; an `Int64` index near a string's bounds (-1 to 12, or an edge); a `Char`, one of
    `STR_PIECES` in Julia's word (the bytes left-aligned), as iterating a string can give it; a
    `UnitRange{Int64}` near a string's bounds, empty sometimes; a `SubString{String}` of a string, from `i` to
    `j` near its bounds (#2199)."""
    k = [2, 2, 2, 1, 1, 3, 4, 5, 5][c.draw(8)]
    if k == 5:
        bs = gen_str_bytes(c)
        i = c.draw(len(bs)) + 1
        j = i - 1 + c.draw(len(bs) + 1 - i) if c.draw(5) else i - 2
        return int("5" + format(i % 2**64, "016x") + format(j % 2**64, "016x") + bs.hex(), 16)
    if k == 2:
        return int("2" + gen_str_bytes(c).hex(), 16)
    if k == 1:
        i = c.draw(13) - 1 if c.draw(5) else [0, 2**63 - 1, -2**63, 2**62][c.draw(3)]
        return int("1" + format(i % 2**64, "016x"), 16)
    if k == 4:
        lo = c.draw(13) - 1
        hi = lo + c.draw(6) - 2 if c.draw(5) else [-1, 2**63 - 1][c.draw(1)]
        return int("4" + format(lo % 2**64, "016x") + format(hi % 2**64, "016x"), 16)
    bs = STR_PIECES[c.draw(len(STR_PIECES) - 1)]
    return int("3" + (bs + bytes(4 - len(bs))).hex(), 16)


def gen_seq_name(c):
    """A function of a `seq` line (#2057), by its index in eval.jl's SEQ_NAMES: `length`, `getindex`, `first`,
    `last`, `iterate`, `lastindex`, `firstindex`."""
    return c.draw(6)


GENERATORS = {
    "intrinsic": gen_intrinsic,
    "callbuiltin": gen_call_builtin,
    "callarity": gen_call_arity,
    "calltag": gen_call_vtag,
    "callword": gen_call_vword,
    "m4prog": gen_m4_program,
    "builtin": gen_builtin,
    "arity": gen_arity,
    "vtag": gen_vtag,
    "vword": gen_vword,
    "seqname": gen_seq_name,
    "sname": gen_str_name,
    "sarity": gen_str_arity,
    "sarg": gen_str_arg,
}

CRATE = {
    "driver": f"//{crate_path('eval')}/driver:eval_driver_unproved",
    "binary": f"bazel-bin/{crate_path('eval')}/driver/eval_driver_unproved",
    "ops": {
        "call": ["callbuiltin", "callarity", "calltag", "callword", "calltag", "callword", "calltag", "callword"],
        "seq": ["seqname", "arity", "vtag", "vword", "vtag", "vword", "vtag", "vword"],
        "run": ["m4prog"],
        "floatlit": ["floatlit"],
        "intr": ["intrinsic", "f64any", "f64any", "f64any"],
        "str": ["sname", "sarity", "sarg", "sarg", "sarg"],
    },
}
