"""eval's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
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


EVAL_NAMES = 51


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
    `UInt8`, `Int8`, `UInt16`, `Int16`, `UInt32`, `Int32`, `UInt64`, `Int128`, `UInt128`, #1645), and
    nothing."""
    t = [0, 0, 0, 3, 3, 1, 1, 2, 4, 4][c.draw(9)]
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


GENERATORS = {
    "intrinsic": gen_intrinsic,
    "m4prog": gen_m4_program,
    "builtin": gen_builtin,
    "arity": gen_arity,
    "vtag": gen_vtag,
    "vword": gen_vword,
}

CRATE = {
    "driver": f"//{crate_path('eval')}/driver:eval_driver_unproved",
    "binary": f"bazel-bin/{crate_path('eval')}/driver/eval_driver_unproved",
    "ops": {
        "call": ["builtin", "arity", "vtag", "vword", "vtag", "vword", "vtag", "vword"],
        "run": ["m4prog"],
        "floatlit": ["floatlit"],
        "intr": ["intrinsic", "f64any", "f64any", "f64any"],
    },
}
