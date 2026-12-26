"""types's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


# The `types` oracle's leaves (tools/julia/difftest/types.jl's `LEAVES`), by their bytes, and its
# constructions: a union, tuple or `Vararg` tuple of the last n types (the base plus n), `Type{t}` and
# `Core.TypeEgal{t}` of the last one.
(INT64, INT8, FLOAT64, BOOL, NOTHING, REAL, INTEGER, SIGNED, ANY, BOTTOM, NUMBER, DATATYPE, UNION_T, UNIONALL,
 TYPEEQ, TYPEOFBOTTOM) = range(16)
UNION_OF, TUPLE_OF, VARARG_OF, TYPE_OF, EGAL_OF = 16, 32, 48, 64, 65


class Program(bytes):
    """A program's bytes as an operand, written two hex digits to a byte (`line`), so that a leading zero
    byte stays (#1657): the `types` driver and oracle read it with `hex_bytes`, where a number's hex would
    drop it."""


def gen_type_program(c, ranges=False):
    """A program of type constructions for the `types` driver (#561): leaves (builtins, `Any`,
    `Union{}`, the kinds; with `ranges`, also `UnitRange{Int64}`, `Base`'s, which a union orders first,
    #1377), `Type{t}`, `Core.TypeEgal{t}` (#655), unions of up to 4, tuples of up to 4, and `Vararg`
    tuples; mostly leaves early on."""
    out = bytearray()
    for i in range(1 + c.draw(9)):
        k = c.draw(11)
        if k < 5 or i < 2:
            out.append(UNITRANGE if ranges and c.draw(7) == 0 else c.draw(TYPEOFBOTTOM))
        elif k == 10:
            out.append(TYPE_OF)
        elif k == 11:
            out.append(EGAL_OF)
        elif k < 7:
            out.append(UNION_OF + 1 + c.draw(3))
        elif k < 9:
            out.append(TUPLE_OF + c.draw(4))
        else:
            out.append(VARARG_OF + c.draw(3))
    # End on a construction or two, so that the result is mostly a union or a tuple.
    for _ in range(1 + c.draw(1)):
        out.append([UNION_OF + 2, UNION_OF + 3, TUPLE_OF + 2, VARARG_OF + 1][c.draw(3)])
    return Program(out)


UNITRANGE, BINDER, ABSTRACTVECTOR, SEP = 66, 80, 96, 255


def gen_subenv_program(c):
    """A `subenv` case (#1230): one or two binders with bound codes (mostly none, else `<:Integer` or
    `>:Integer`), a closed left side (mostly a tuple of concrete leaves, `UnitRange{Int64}` among them,
    now and then `Type{}` of one), and an open body shaped like it: each element a binder,
    `Type{binder}`, `Union{binder, leaf}` (#1240), `AbstractVector{binder}`, the left side's own leaf or
    another, any of them sometimes in a union with a leaf either way round (#1231), sometimes with a
    `Vararg` binder tail or an element more or fewer; the left side is sometimes a union of two tuples
    (#1231 layer 2). Each binder appears in the body, though in a union Julia may leave it undetermined
    (`open`)."""
    n = 1 + c.draw(1)
    out = bytearray([n])
    for _ in range(n):
        out.append([0, 0, 0, 1, 2][c.draw(4)])
    left = [INT64, INT8, FLOAT64, BOOL, NOTHING, UNITRANGE, INTEGER, REAL, ANY]
    binder = lambda: BINDER + c.draw(n - 1)
    if c.draw(5) == 0:
        # A bare body has one binder.
        out = bytearray([1, out[1]])
        binder = lambda: BINDER
        x = left[c.draw(len(left) - 1)]
        out += bytes([x, SEP])
        out += bytes([binder()] if c.draw(1) else [binder(), ABSTRACTVECTOR])
        return Program(out)
    m = 1 + c.draw(2)
    xs = [left[c.draw(5) if c.draw(3) else c.draw(len(left) - 1)] for _ in range(m)]
    # Now and then a left element is `Type{x}`, for a body's `Type{binder}` (#1240).
    types = [c.draw(5) == 0 for _ in range(m)]
    out += b"".join(bytes([x, TYPE_OF] if t else [x]) for x, t in zip(xs, types)) + bytes([TUPLE_OF + m])
    # Sometimes a union of two tuples on the left (#1231 layer 2): the search matches each.
    if c.draw(5) == 0:
        ys = [left[c.draw(5) if c.draw(3) else c.draw(len(left) - 1)] for _ in range(m)]
        out += bytes(ys + [TUPLE_OF + m, UNION_OF + 2])
    out.append(SEP)
    om = max(n, min(3, m + [0, 0, 0, 0, 1, -1][c.draw(5)]))
    body = bytearray()
    for i in range(om):
        # The first `n` elements mention each binder once, so none is left undetermined.
        k = c.draw(2) if i < n else c.draw(5)
        b = BINDER + i if i < n else binder()
        el = bytearray()
        if k < 2:
            # Sometimes the binder sits in `Type{}` or a union with a leaf (#1240).
            shape = c.draw(7)
            if shape == 0 or (i < m and types[i] and shape < 4):
                el += bytes([b, TYPE_OF])
            elif shape == 1:
                el += bytes([b, left[c.draw(len(left) - 1)], UNION_OF + 2])
            else:
                el.append(b)
        elif k == 2:
            el += bytes([b, ABSTRACTVECTOR])
        elif k == 3 and i < m:
            el.append(xs[i])
        else:
            el.append(left[c.draw(len(left) - 1)])
        # Sometimes any element is in a union with a leaf, either way round (#1231): the search
        # chooses a member.
        if c.draw(7) == 0:
            other = bytes([left[c.draw(len(left) - 1)]])
            el = (el + other if c.draw(1) else other + el) + bytes([UNION_OF + 2])
        body += el
    if c.draw(4) == 0:
        body.append(binder())
        body.append(VARARG_OF + om)
    else:
        body.append(TUPLE_OF + om)
    out += body
    return Program(out)


# Leaves for `subopen`, and the supertypes a right side may widen each to.
SUBOPEN_LEAVES = [INT64, INTEGER, BOOL, FLOAT64]
SUBOPEN_UP = {INT64: [INT64, INTEGER, REAL, ANY], INTEGER: [INTEGER, REAL, ANY], BOOL: [BOOL, INTEGER, ANY],
              FLOAT64: [FLOAT64, REAL, ANY]}


def subopen_element(c, n, i):
    """A `subopen` side's element as a shape: a binder (`"b"`), a leaf (`"l"`), a union of a binder
    and a leaf (`"u"`), or `AbstractVector{}` of a binder (`"vb"`) or a leaf (`"vl"`). The first `n`
    elements mention each of the `n` binders."""
    b = i if i < n else c.draw(n - 1) if n else None
    x = SUBOPEN_LEAVES[c.draw(len(SUBOPEN_LEAVES) - 1)]
    k = c.draw(5) if b is not None else 1 + c.draw(1) * 3
    return [("b", b, x), ("b", b, x), ("l", b, x), ("u", b, x), ("vb", b, x), ("vl", b, x)][k] if b is not None \
        else [("l", b, x), ("vl", b, x)][k // 4]


def subopen_bytes(el):
    k, b, x = el
    return {"b": [BINDER + (b or 0)], "l": [x], "u": [BINDER + (b or 0), x, UNION_OF + 2],
            "vb": [BINDER + (b or 0), ABSTRACTVECTOR], "vl": [x, ABSTRACTVECTOR]}[k]


def subopen_widen(c, el, nb):
    """A right element over a left one, mostly one that holds it: a leaf widened, a binder as one of
    the right's binders or `Any`, an invariant part as it is or over a right binder; now and then any."""
    k, b, x = el
    rb = c.draw(nb - 1) if nb else None
    if c.draw(5) == 0:
        return subopen_element(c, nb, nb)
    if k == "l":
        up = SUBOPEN_UP[x]
        return ("l", None, up[c.draw(len(up) - 1)]) if rb is None or c.draw(2) else ("b", rb, x)
    if k in ("b", "u"):
        if rb is not None and c.draw(2):
            return ("b", rb, x) if k == "b" or c.draw(1) else ("u", rb, x)
        return ("l", None, ANY)
    if k == "vl":
        return ("vl", None, x) if rb is None or c.draw(1) else ("vb", rb, x)
    return ("vb", rb, x) if rb is not None else ("vl", None, INT64)


def gen_subopen_program(c):
    """A `subopen` case (#1385): a left side with 1 or 2 ∀ binders (bound codes none, `<:Integer`,
    `>:Integer`, `Int64<:T<:Int64`), 255, and a right side with 0 to 2 binders. Each side is a tuple
    of 1 to 3 elements, or now and then a bare `AbstractVector{}`; the right side's elements mostly
    widen the left's (`subopen_widen`), so that `a <: b` holds about as often as not."""
    na, nb = 1 + c.draw(1), c.draw(2)
    m = max(na, 1 + c.draw(2))
    codes = lambda n: [[0, 0, 1, 2, 3][c.draw(4)] for _ in range(n)]
    left = [subopen_element(c, na, i) for i in range(m)]
    right = [subopen_widen(c, el, nb) for el in left]
    # The right side mentions each of its binders.
    for i in range(nb):
        if not any(r[1] == i and r[0] in ("b", "u", "vb") for r in right):
            right.append(("b", i, INT64))
    if len(right) > 4:
        right = right[:4]
    out = bytearray([na] + codes(na))
    if c.draw(7) == 0:
        out += bytes([BINDER, ABSTRACTVECTOR])
    else:
        out += b"".join(bytes(subopen_bytes(el)) for el in left) + bytes([TUPLE_OF + m])
    out += bytes([SEP, nb] + [[0, 0, 0, 0, 1, 3][c.draw(5)] for _ in range(nb)])
    out += b"".join(bytes(subopen_bytes(el)) for el in right) + bytes([TUPLE_OF + len(right)])
    return Program(out)


# `gnorm`'s `where Tk` step (111 + k), and its leaves: concrete, abstract, `Any`, now and then `Union{}`.
WHERE_OF = 112
GNORM_LEAVES = [INT64, INT8, INTEGER, REAL, ANY, BOOL, SIGNED, UNITRANGE]


def gnorm_term(c, scope, fresh, depth):
    """A `gnorm` term over the variables in `scope`, as program bytes that push one type. `fresh` is the
    list of variables made so far: a `where` makes the next (up to 3), and its body mentions it."""
    k = c.draw(11) if depth < 3 else c.draw(3)
    if k < 3 and scope:
        return bytes([BINDER + scope[c.draw(len(scope) - 1)]])
    if k < 4 or (k < 3 and not scope):
        return bytes([GNORM_LEAVES[c.draw(len(GNORM_LEAVES) - 1)] if c.draw(15) else BOTTOM])
    if k < 6 and len(fresh) < 3:
        v = len(fresh)
        fresh.append(v)
        inner = scope + [v]
        # The body mentions its variable: as an element beside others, or alone under a constructor.
        m = c.draw(2)
        shape = c.draw(4)
        parts = [bytes([BINDER + v])] + [gnorm_term(c, inner, fresh, depth + 1) for _ in range(m)]
        if c.draw(1):
            parts = parts[::-1]
        if shape == 0 and m:
            body = b"".join(parts) + bytes([UNION_OF + m + 1])
        elif shape == 1 and m:
            body = b"".join(parts) + bytes([VARARG_OF + m])
        elif shape == 2:
            body = parts[0] + bytes([[ABSTRACTVECTOR, TYPE_OF][c.draw(1)]])
        else:
            body = b"".join(parts) + bytes([TUPLE_OF + m + 1])
        return body + bytes([WHERE_OF + v])
    if k == 6:
        return gnorm_term(c, scope, fresh, depth + 1) + bytes([TYPE_OF])
    if k == 7:
        return gnorm_term(c, scope, fresh, depth + 1) + bytes([ABSTRACTVECTOR])
    if k == 8:
        return gnorm_term(c, scope, fresh, depth + 1) + gnorm_term(c, scope, fresh, depth + 1) + bytes([UNION_OF + 2])
    m = c.draw(2)
    return b"".join(gnorm_term(c, scope, fresh, depth + 1) for _ in range(m + 1)) + bytes([VARARG_OF + m if k == 11 else TUPLE_OF + m + 1])


def gen_gnorm_program(c):
    """A `gnorm` case (#1370): up to 3 variables `T1`… with bound codes (none, `<:Integer`, `>:Integer`,
    `Int64<:T<:Int64`, `<:Int64`, `<:Union{}`, `<:` the one before), each made by a `where` around a
    body that mentions it (`gnorm_term`), and the whole applied, mostly as a tuple's element, so that
    Julia normalizes it (#1228): `Tuple{p}`, `Tuple{p, leaf}`, `Tuple{Vararg{p}}`, `AbstractVector{p}`,
    `Union{p, leaf}`, `Type{p}`, or `p` itself."""
    fresh = []
    t = c.draw(8)
    body = gnorm_term(c, [], fresh, 0)
    if not fresh:
        fresh.append(0)
        body = body + bytes([BINDER]) + bytes([TUPLE_OF + 2, WHERE_OF])
    leaf = bytes([GNORM_LEAVES[c.draw(len(GNORM_LEAVES) - 1)]])
    top = [bytes([TUPLE_OF + 1]), bytes([TUPLE_OF + 1]), bytes([TUPLE_OF + 1]), leaf + bytes([TUPLE_OF + 2]),
           bytes([VARARG_OF]), bytes([ABSTRACTVECTOR]), leaf + bytes([UNION_OF + 2]), bytes([TYPE_OF]), b""][t]
    codes = [[0, 0, 1, 2, 3, 4, 4, 5, 6, 6][c.draw(9)] for _ in fresh]
    return Program(bytes([len(fresh)] + codes) + body + top)


# Inner binders in an open program (#1518): open one with a bound code, the innermost open one, close it.
INNER_OPEN, INNER_VAR, INNER_CLOSE = 112, 79, 127


def subinner_left(c, n, i):
    """A `subinner` left element as a shape: an inner ∀ (`"i"`, mostly `Int64<:U<:Int64`, code 3) under
    `AbstractVector{}` (`"iv"`), under two (`"ivv"`), in a tuple (`"it"`) or bare (`"iu"`); else a leaf
    (`"l"`), `AbstractVector{}` of one (`"vl"`), or one of the `n` outer binders (`"b"`), which need not
    be mentioned."""
    x = SUBOPEN_LEAVES[c.draw(len(SUBOPEN_LEAVES) - 1)]
    code = [3, 3, 3, 0, 1, 2][c.draw(5)]
    shapes = ["iv", "iv", "ivv", "ivv", "it", "iu", "l", "vl", "b", "iv"]
    return (shapes[c.draw(len(shapes) - 1)], c.draw(n - 1), x, code)


def subinner_bytes(el):
    k, b, x, code = el
    i = [INNER_OPEN + code]
    return {"b": [BINDER + (b or 0)], "l": [x], "vl": [x, ABSTRACTVECTOR],
            "iv": i + [INNER_VAR, ABSTRACTVECTOR, INNER_CLOSE], "ivv": i + [INNER_VAR, ABSTRACTVECTOR, INNER_CLOSE, ABSTRACTVECTOR],
            "it": i + [INNER_VAR, TUPLE_OF + 1, INNER_CLOSE], "iu": i + [INNER_VAR, INNER_CLOSE],
            "sv": [BINDER + (b or 0), ABSTRACTVECTOR], "svv": [BINDER + (b or 0), ABSTRACTVECTOR, ABSTRACTVECTOR],
            "st": [BINDER + (b or 0), TUPLE_OF + 1], "vvl": [x, ABSTRACTVECTOR, ABSTRACTVECTOR], "tl": [x, TUPLE_OF + 1]}[k]


def subinner_right(c, el, rb):
    """A right element over a left one: mostly the same shape with right binder `rb` where the inner ∀
    was (an ∃ binder outside an inner ∀, Julia's `depth0`), or, with `rb` none, `Int64` or another leaf
    there; now and then `Any` or an inner ∀ on the right too."""
    k, b, x, code = el
    y = [INT64, INT64, x, SUBOPEN_LEAVES[c.draw(len(SUBOPEN_LEAVES) - 1)]][c.draw(3)]
    if rb is None and c.draw(9) == 0:
        return ("l", None, ANY, 0)
    if rb is None and c.draw(9) == 0:
        return ("iv", None, x, [0, 3][c.draw(1)])
    if k in ("iv", "vl"):
        return ("sv", rb, x, 0) if rb is not None else ("vl", None, y, 0)
    if k == "ivv":
        return ("svv", rb, x, 0) if rb is not None else ("vvl", None, y, 0)
    if k == "it":
        return ("st", rb, x, 0) if rb is not None else ("tl", None, [y, INTEGER, ANY][c.draw(2)], 0)
    if k in ("iu", "l"):
        return ("b", rb, x, 0) if rb is not None else ("l", None, [y, INTEGER, REAL, ANY][c.draw(3)], 0)
    return ("b", rb, x, 0) if rb is not None else ("l", None, ANY, 0)


def gen_subinner_program(c):
    """A `subinner` case (#1518, the `subopen` op on other programs): a left side with 1 or 2 outer
    binders (a program can't start with a zero byte) whose tuple of 1 to 3 elements holds inner ∀s
    (`subinner_left`), mostly with bounds that are one type, under `AbstractVector{}` (invariant) or in
    a tuple (covariant); and a right side shaped like it (`subinner_right`), each element over a binder
    of its own (up to 2) or none, so that the ∃ binders sit outside the inner ∀s, where Julia's `depth0`
    rule decides, and `a <: b` holds about as often as not."""
    na = 1 + c.draw(1)
    m = 1 + c.draw(2)
    left = [subinner_left(c, na, i) for i in range(m)]
    right = []
    nb = 0
    for el in left:
        rb = None
        if nb < 2 and c.draw(2) > 0:
            # A binder already used, now and then, for a diagonal or a shared ∃ binder.
            rb = c.draw(nb - 1) if nb and c.draw(3) == 0 else nb
            nb = max(nb, rb + 1)
        right.append(subinner_right(c, el, rb))
    out = bytearray([na] + [[0, 0, 1, 3][c.draw(3)] for _ in range(na)])
    if m == 1 and c.draw(3) == 0:
        out += bytes(subinner_bytes(left[0]))
        rest = bytes(subinner_bytes(right[0]))
    else:
        out += b"".join(bytes(subinner_bytes(el)) for el in left) + bytes([TUPLE_OF + m])
        rest = b"".join(bytes(subinner_bytes(el)) for el in right) + bytes([TUPLE_OF + m])
    out += bytes([SEP, nb] + [[0, 0, 0, 1, 3][c.draw(4)] for _ in range(nb)]) + rest
    return Program(out)


# Bound codes for a binder whose upper bound is a union of arms (#1518), and the arms.
ARM_CODES = {4: [INT64, FLOAT64], 5: [DATATYPE, UNIONALL], 6: [INT64, BOOL, FLOAT64]}


def gen_subarm_program(c):
    """A `subarm` case (#1518, the `subopen` op on other programs), aimed at Julia's ∀ arm split: a left
    binder `T1` whose upper bound is a union of arms (mostly `Union{Int64,Float64}`, now and then the
    kinds, which mustn't split, or three arms), sometimes a second binder; a body of 1 to 3 elements,
    mostly `T1` twice or more (diagonal), else a leaf or `AbstractVector{T1}` (invariant); and a right
    side: the union of the body with each arm for `T1`, mostly in full, sometimes with an arm dropped or
    mixed (`Tuple{Int64,Float64}`), or a tuple of the arms' union, `Tuple{S,S} where S`, or `Real`s."""
    code = [4, 4, 4, 6, 5][c.draw(4)]
    arms = ARM_CODES[code]
    na = 1 + (c.draw(3) == 0)
    m = 1 + c.draw(2)
    kinds = [["t", "t", "t", "t", "l", "v"][c.draw(5)] for _ in range(m)]
    if c.draw(4) > 0 and kinds.count("t") < 2:
        kinds[:2] = ["t", "t"] if m > 1 else ["t"]
    leaf = [INT64, INTEGER, NOTHING][c.draw(2)]
    wrap = m > 1 or c.draw(1) == 1

    def body(x, alt=None):
        out, seen = [], 0
        for k in kinds:
            if k == "t":
                seen += 1
                out += [alt if (alt is not None and seen == 2) else x]
            elif k == "l":
                out += [leaf]
            else:
                out += [x, ABSTRACTVECTOR]
        return out + ([TUPLE_OF + m] if wrap else [])

    left = body(BINDER)
    out = bytearray([na, code] + ([[0, 4][c.draw(1)]] if na == 2 else [])) + bytes(left)
    nb, codes = 0, []
    r = c.draw(9)
    if r < 6:
        picks = list(arms)
        if c.draw(1):
            picks.reverse()
        if r == 4 and len(picks) > 1:
            picks.pop(c.draw(len(picks) - 1))
        rest = b"".join(bytes(body(a, arms[0] if r == 5 and a != arms[0] else None)) for a in picks)
        if len(picks) > 1:
            rest += bytes([UNION_OF + len(picks)])
    elif r == 6:
        u = bytes(arms) + bytes([UNION_OF + len(arms)])
        rest = b"".join(u if k == "t" else bytes([leaf]) if k == "l" else u + bytes([ABSTRACTVECTOR]) for k in kinds)
        rest += bytes([TUPLE_OF + m] if wrap else [])
    elif r == 7:
        nb, codes = 1, [0]
        rest = bytes(body(BINDER))
    else:
        rest = bytes(body([REAL, ANY][c.draw(1)]))
    out += bytes([SEP, nb] + codes) + rest
    return Program(out)


# Leaves for specificity, most telling first: the numeric tower, `Any`, then the kinds and the rest.
MS_LEAVES = [INT64, INTEGER, REAL, ANY, SIGNED, FLOAT64, INT8, DATATYPE, UNION_T, TYPEOFBOTTOM, TYPEEQ, UNIONALL,
             BOOL, NOTHING, NUMBER, BOTTOM]


def ms_tree(c, d, egal=False):
    """A type for `ms` as a tree: a leaf, `Type{t}`, a union of 2 to 4 (the most the drivers' union op
    takes), a tuple of up to 3, a `Vararg` tuple of up to 2 fixed elements and its rest, or, with
    `egal`, `Core.TypeEgal{t}` (#655)."""
    k = c.draw(8 if egal else 7) if d > 0 else 0
    if k <= 2:
        return ("leaf", MS_LEAVES[c.draw(len(MS_LEAVES) - 1)])
    if k == 3:
        return ("type", ms_tree(c, d - 1, egal))
    if k == 4:
        return ("union", [ms_tree(c, d - 1, egal) for _ in range(2 + c.draw(2))])
    if k == 5:
        return ("tuple", [ms_tree(c, d - 1, egal) for _ in range(c.draw(3))])
    if k == 8:
        return ("egal", ms_tree(c, d - 1, egal))
    return ("va", [ms_tree(c, d - 1, egal) for _ in range(c.draw(2))], ms_tree(c, d - 1, egal))


def ms_mutate(c, t):
    """A type near `t`: a leaf swapped, a union or tuple member added or dropped, a `Vararg` added or
    dropped, or the same done one level down."""
    kind = t[0]
    if kind == "leaf":
        return ("leaf", MS_LEAVES[c.draw(len(MS_LEAVES) - 1)])
    if kind in ("type", "egal"):
        return (kind, ms_mutate(c, t[1])) if c.draw(1) == 0 else ms_tree(c, 1)
    xs = list(t[1])
    k = c.draw(3)
    if k == 0 and xs:
        i = c.draw(len(xs) - 1)
        xs[i] = ms_mutate(c, xs[i])
    elif k == 1:
        xs.append(ms_tree(c, 1))
    elif k == 2 and len(xs) > (2 if kind == "union" else 0):
        xs.pop(c.draw(len(xs) - 1))
    if kind == "union":
        return ("union", xs)
    if kind == "tuple":
        return ("va", xs, ms_tree(c, 1)) if k == 3 else ("tuple", xs)
    return ("tuple", xs) if k == 3 else ("va", xs, ms_mutate(c, t[2]) if k == 0 and not t[1] else t[2])


def ms_emit(t, out):
    kind = t[0]
    if kind == "leaf":
        out.append(t[1])
    elif kind == "type":
        ms_emit(t[1], out)
        out.append(TYPE_OF)
    elif kind == "egal":
        ms_emit(t[1], out)
        out.append(EGAL_OF)
    elif kind == "union":
        for x in t[1]:
            ms_emit(x, out)
        out.append(UNION_OF + len(t[1]))
    elif kind == "tuple":
        for x in t[1]:
            ms_emit(x, out)
        out.append(TUPLE_OF + len(t[1]))
    else:
        for x in t[1]:
            ms_emit(x, out)
        ms_emit(t[2], out)
        out.append(VARARG_OF + len(t[1]))


def gen_ms_program(c):
    """Two types for `ms` (#638), the second most often a mutation of the first, so that both are
    often ordered: `Any` first, then the two."""
    a = ms_tree(c, 3, egal=True)
    b = ms_mutate(c, a) if c.draw(2) > 0 else ms_tree(c, 3, egal=True)
    out = bytearray([ANY])
    ms_emit(a, out)
    ms_emit(b, out)
    return Program(out)


# Concrete argument types for a call: `Int64`, `Int8`, `Float64`, `Bool`, `Nothing`. What each leaf
# admits of them.
CALL_LEAVES = [INT64, INT8, FLOAT64, BOOL, NOTHING]
ADMITS = {INT64: [INT64], INT8: [INT8], FLOAT64: [FLOAT64], BOOL: [BOOL], NOTHING: [NOTHING],
          REAL: [INT64, INT8, FLOAT64, BOOL], INTEGER: [INT64, INT8, BOOL], SIGNED: [INT64, INT8],
          ANY: [INT64, INT8, FLOAT64, BOOL, NOTHING], NUMBER: [INT64, INT8, FLOAT64, BOOL]}
# Types passed as values (#655): the argument's type is `Core.TypeEgal{T}` (the driver's op 65), which
# `Type{T}`, `DataType` (for these, all datatypes), `Any` and `Type` admit.
TYPE_ARGS = [INT64, INT8, FLOAT64, BOOL, NOTHING, INTEGER, ANY, DATATYPE]


def type_arg(c):
    """A type value's argument type: a leaf, then `Core.TypeEgal{…}` of it."""
    return [TYPE_ARGS[c.draw(len(TYPE_ARGS) - 1)], EGAL_OF]


def call_elem(c, t):
    """An argument type, as bytes, that `t` admits when one can be read off it (a concrete type, or a
    type value for `Type{T}`, `DataType` and now and then `Any`); else any."""
    if t[0] == "leaf" and t[1] == DATATYPE:
        return type_arg(c)
    if t[0] == "leaf" and t[1] in ADMITS:
        if t[1] == ANY and c.draw(3) == 0:
            return type_arg(c)
        xs = ADMITS[t[1]]
        return [xs[c.draw(len(xs) - 1)]]
    if t[0] == "type" and t[1][0] == "leaf" and t[1][1] in TYPE_ARGS:
        return [t[1][1], EGAL_OF]
    if t[0] == "union":
        return call_elem(c, t[1][c.draw(len(t[1]) - 1)])
    return type_arg(c) if c.draw(4) == 0 else [CALL_LEAVES[c.draw(len(CALL_LEAVES) - 1)]]


def no_bottom(t):
    """`t` with each `Union{}` leaf made `Any`, so that no tuple in it holds `Union{}`."""
    if t[0] == "leaf":
        return ("leaf", ANY) if t[1] == BOTTOM else t
    if t[0] in ("type", "egal"):
        return t
    if t[0] == "va":
        return ("va", [no_bottom(x) for x in t[1]], no_bottom(t[2]))
    return (t[0], [no_bottom(x) for x in t[1]])


def sig_elem(c, d):
    """A signature's element: as `ms_tree`, but never holding `Union{}` where a tuple can't."""
    return no_bottom(ms_tree(c, d))


def sig_tree(c):
    """A method's signature: a tuple of up to 3 elements, or up to 2 and a `Vararg`."""
    if c.draw(2) < 2:
        return ("tuple", [sig_elem(c, 1) for _ in range(c.draw(3))])
    return ("va", [sig_elem(c, 1) for _ in range(c.draw(2))], sig_elem(c, 1))


def gen_dispatch_program(c):
    """A table of 1 to 4 signatures, later ones often a mutation of an earlier one (or the same, a
    redefinition), and a call (#640). The call's arguments are, most often, read off a signature, so
    that it applies: an element's admitted concrete type, or a type value (`Core.TypeEgal{T}`, #655)
    for `Type{T}`, `DataType` and now and then `Any`, and up to 2 more for a `Vararg`."""
    n = 1 + c.draw(3)
    sigs = []
    if c.draw(3) == 0:
        # `(x, y)` and `(y, x)` from the numeric tower, called with `Int64`s and `Int8`s, which both
        # admit: ambiguous, unless one pair is more specific.
        tower = [0, 7, 6, 5, 10, 8]
        x, y = tower[c.draw(5)], tower[c.draw(5)]
        sigs = [("tuple", [("leaf", x), ("leaf", y)]), ("tuple", [("leaf", y), ("leaf", x)])]
        n = max(n, 2)
    for _ in range(n - len(sigs)):
        k = c.draw(4)
        if sigs and k == 0:
            s = ms_mutate(c, sigs[c.draw(len(sigs) - 1)]) if c.draw(2) > 0 else sigs[c.draw(len(sigs) - 1)]
        elif sigs and k == 1 and sigs[-1][0] == "tuple":
            s = ("tuple", list(reversed(sigs[-1][1])))  # `(x, y)` then `(y, x)`: ambiguous between them
        else:
            s = sig_tree(c)
        sigs.append(s)
    if len(sigs) >= 2 and sigs[0][0] == "tuple" and len(sigs[0][1]) == 2 and sigs[1] == ("tuple", list(reversed(sigs[0][1]))) and c.draw(1) == 0:
        elems = [[[0, 1][c.draw(1)]], [[0, 1][c.draw(1)]]]
    elif c.draw(4) > 0:
        s = sigs[c.draw(len(sigs) - 1)]
        elems = [call_elem(c, e) for e in s[1]]
        if s[0] == "va":
            elems += [call_elem(c, s[2]) for _ in range(c.draw(2))]
    else:
        elems = [[CALL_LEAVES[c.draw(len(CALL_LEAVES) - 1)]] for _ in range(c.draw(3))]
    elems = elems[:4]  # the tuple op takes at most 4
    out = bytearray([n])
    for s in sigs:
        ms_emit(s, out)
    for e in elems:
        out += bytes(e)
    out.append(32 + len(elems))
    return Program(out)


def gen_wdispatch_program(c):
    """A `wdispatch` case (#1234): a `where` signature and a call as a `subenv` case draws them (the call is
    its left side), then 0 to 2 signatures without binders, defined after it: the call's own type (so both
    apply, and specificity decides), or a drawn one (`sig_tree`)."""
    p = gen_subenv_program(c)
    n = p[0]
    sep = p.index(SEP)
    codes, left, body = p[1:1 + n], p[1 + n:sep], p[sep + 1:]
    m = c.draw(2)
    out = bytearray([n]) + codes + bytes([m])
    for _ in range(m):
        if c.draw(1):
            out += left
        else:
            ms_emit(sig_tree(c), out)
    out += left + bytes([SEP]) + body
    return Program(out)

def gen_value_program(c):
    """A value for `typeof` (#652): leaves (`1`, `1.0`, `true`, `nothing`, `1:3`, five types) and tuples of up
    to 4, nested, starting with a leaf (byte 0, `1`, among them: a `Program` keeps it, #1657)."""
    out = bytearray([c.draw(9)])
    for _ in range(c.draw(10)):
        out.append(c.draw(9) if c.draw(2) > 0 else 32 + c.draw(4))
    return Program(out)


def gen_vhash_program(c):
    """A value for `vhash` (#1652): `typeof`'s leaves and twelve more (`-1`, `false`, `-0.0`, `:a`, `:b`, `+`,
    `1.5`, and instances of structs of `Main`), tuples of up to 4 and `Q(x)` around any, nested; it starts
    with a leaf."""
    out = bytearray([c.draw(21)])
    for _ in range(c.draw(10)):
        k = c.draw(5)
        out.append(c.draw(21) if k > 1 else (40 if k == 1 else 32 + c.draw(4)))
    return Program(out)


def gen_gthash_program(c):
    """A `UnionAll` for `gthash` (#1652): 1 or 2 binders, each bounded none, `<:Integer` or `>:Integer`, over a
    body of leaves (no `Union{}`), variables, tuples, `Vararg` tuples, `Type{…}` and `AbstractVector{…}`. Each
    binder's variable occurs (Julia drops a binder whose variable doesn't), and no union is built, as the
    driver doesn't normalize one."""
    n = 1 + c.draw(1)
    out = bytearray([n] + [c.draw(2) for _ in range(n)])
    depth = 0
    for k in range(n):
        out.append(80 + k)
        depth += 1
    for _ in range(c.draw(8)):
        r = c.draw(5)
        if r == 0:
            out.append([0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15][c.draw(14)])
            depth += 1
        elif r == 1:
            out.append(80 + c.draw(n - 1))
            depth += 1
        elif r == 2 and depth >= 1:
            out.append(64 if c.draw(1) else 96)
        elif r == 3:
            m = c.draw(min(depth, 4))
            out.append(32 + m)
            depth = depth - m + 1
        elif r == 4 and depth >= 1:
            m = c.draw(min(depth - 1, 3))
            out.append(48 + m)
            depth = depth - m
    # Gather everything left into one tuple, so every variable stays in the body; a body that is a bare
    # variable goes in a tuple too, as Julia makes `T where lb<:T<:ub` its upper bound.
    while depth > 1:
        m = min(depth, 4)
        out.append(32 + m)
        depth = depth - m + 1
    if 80 <= out[-1] < 80 + n:
        out.append(33)
    return Program(out)


GENERATORS = {
    "typeprog": gen_type_program,
    "rangeprog": lambda c: gen_type_program(c, ranges=True),
    "subenvprog": gen_subenv_program,
    "subopenprog": gen_subopen_program,
    "subinnerprog": gen_subinner_program,
    "subarmprog": gen_subarm_program,
    "msprog": gen_ms_program,
    "dispatchprog": gen_dispatch_program,
    "wdispatchprog": gen_wdispatch_program,
    "valueprog": gen_value_program,
    "vhashprog": gen_vhash_program,
    "gthashprog": gen_gthash_program,
    "gnormprog": gen_gnorm_program,
}

CRATE = {
    "driver": f"//{crate_path('types')}/driver:types_driver_unproved",
    "binary": f"bazel-bin/{crate_path('types')}/driver/types_driver_unproved",
    "ops": {
        "normal": ["rangeprog"],
        "idem": ["rangeprog"],
        "sub": ["rangeprog"],
        "meet": ["msprog"],
        "ms": ["msprog"],
        "dispatch": ["dispatchprog"],
        "wdispatch": ["wdispatchprog"],
        "typeof": ["valueprog"],
        "vhash": ["vhashprog"],
        "gthash": ["gthashprog"],
        "flags": ["rangeprog"],
        "thash": ["rangeprog"],
        "layout": ["typeprog"],
        "subenv": ["subenvprog"],
        "subopen": ["subopenprog"],
        "gnorm": ["gnormprog"],
        "subinner": ["subinnerprog"],
        "subarm": ["subarmprog"],
    },
}
