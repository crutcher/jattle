"""lower's generators and operations for tools/python/difftest.py (#1768). What other crates use too is in
common.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


def cyclic_prints(c):
    """Up to three mutable instances, each field set to a number or to one of them, bare, in a tuple or in
    an immutable struct, so that they often hold themselves; then each printed (#836)."""
    count = 1 + c.draw(2)
    one = lambda: b"c%d" % c.draw(count - 1)
    held = lambda: [b"1", one(), b"(" + one() + b",)", b"(" + one() + b", 2)", b"K(" + one() + b")", b"K((" + one() + b", :s))",
                    b"(K(" + one() + b"), " + one() + b")"][c.draw(6)]
    stmts = [b"mutable struct C\n    x\n    y\nend", b"struct K\n    x\nend"]
    stmts += [b"c%d = C(0, 0)" % k for k in range(count)]
    for k in range(count):
        stmts.append(b"c%d.x = " % k + held())
        if c.draw(1):
            stmts.append(b"c%d.y = " % k + held())
    stmts += [b"println(c%d)" % k for k in range(count)]
    stmts.append(b"println(" + held() + b")")
    stmts.append(b"println(" + one() + b".x)")
    return stmts


def gen_type_run_program(c):
    """Programs that ask about types (#740, layer 3b): up to three abstract types and two structs, each
    under a builtin abstract type or one defined before it; then `typeof(v)`, `isa(v, T)`, `v isa T`,
    `S <: T` and `R <: S <: T` printed, over values (integers, floats, `Bool`s, `nothing`, tuples, the
    structs' instances, built with an integer or a float the converting constructor converts, functions, symbols, tuples that hold
    types, #1004) and types (builtin, concrete and abstract, `Function`, `Symbol`, curly ones
    (`Union{…}`, `Tuple{…}`, `Type{Int}`, nested), and the defined
    ones). A type's own type (`typeof(Int)`, its kind). A struct's field by its name (`S0(3).x`), and its type (`fieldtype(S0, 1)`, `fieldtype(S0, :x)`), and
    `fieldtype` of tuples and unions (#836).
    `convert(T, v)` among Int64, Float64 and Bool, to abstract types, whether or not `v` is in them, and to
    `Union{Nothing, T}` (#836; an inexact one
    is an `InexactError`). Type assertions that hold, `v::T` and `typeassert(v, T)` (#2080). A quarter of them also print mutable structs whose fields hold one another, bare, in
    tuples and in structs (`cyclic_prints`, #836). Now and then a type is called (#1052). Now and then it ends with a `TypeError` (`isa`, `<:` or a type assertion given a value that
    isn't a type, or a type assertion that fails), a `FieldError`, or a local's type declared twice.
    Now and then a curly is called, `Tuple{Int, Real}((2.0, 1))` (#2089). Typed locals in a function
    (#2080): `local x::T = v`, `x::T = v`, or the declaration after the assignment, assigned again now
    and then, with `convert`'s types and values."""
    abstract = [b"Any", b"Real", b"Number", b"Integer", b"Signed", b"AbstractFloat"]
    types = abstract + [b"Int", b"Int64", b"Bool", b"Float64", b"Nothing", b"Function", b"Unsigned",
             b"Union{Int, Bool}", b"Union{Nothing, Float64}", b"Tuple{}", b"Tuple{Int, Bool}", b"Tuple{Integer, Any}",
             b"Type{Int}", b"Union{Int, Tuple{Bool}}", b"Symbol", b"Union{Symbol, Nothing}", b"Tuple{Type{Int}, Int}",
             b"Tuple{DataType, Int}", b"Tuple{Type, Any}", b"Tuple{Union{Type{Bool}, Tuple{Type{Int}}}, Int}"]
    values = [b"1", b"-7", b"2.5", b"true", b"nothing", b"(1, true)", b"(2.0,)", b"((1, 2), nothing)", b"+", b"isa", b"println",
              b":x", b"(:a, 1)", b"(Int, 1)", b"(Union{Int, Bool}, 1)", b"(Union{}, 1)", b"((Int,), 2)"]
    stmts = []
    for k in range(c.draw(3)):
        name = b"A%d" % k
        stmts.append(b"abstract type " + name + b" <: " + abstract[c.draw(len(abstract) - 1)] + b" end")
        abstract.append(name)
        types.append(name)
    structs = []
    for k in range(c.draw(2)):
        name = b"S%d" % k
        stmts.append(b"struct " + name + b" <: " + abstract[c.draw(len(abstract) - 1)] + b"\n    x::Int\nend")
        types.append(name)
        values.append(name + [b"(%d)", b"(%d.0)", b"(%d.5)"][c.draw(2)] % c.draw(9))
        structs.append(name)
    ty = lambda: types[c.draw(len(types) - 1)]
    val = lambda: values[c.draw(len(values) - 1)]
    conv_types = [b"Int", b"Int64", b"Float64", b"Bool", b"Real", b"Number", b"Any", b"Integer", b"Signed",
                  b"AbstractFloat", b"Union{Nothing, Int}", b"Union{Nothing, Float64}", b"Union{Bool, Nothing}",
                  b"Union{Nothing, Integer}", b"Union{Signed, Nothing}", b"Union{Nothing, AbstractFloat}"]
    conv_values = [b"1", b"0", b"-7", b"2.5", b"2.0", b"0.0", b"-0.0", b"1.0", b"true", b"false", b"9007199254740993"]
    for _ in range(1 + c.draw(5)):
        k = c.draw(9)
        if k == 0:
            stmts.append(b"println(typeof(" + (val() if c.draw(2) else ty()) + b"))")
        elif k == 1:
            stmts.append(b"println(isa(" + val() + b", " + ty() + b"))")
        elif k == 2:
            stmts.append(b"println(" + val() + b" isa " + ty() + b")")
        elif k == 3:
            stmts.append(b"println(" + ty() + b" <: " + ty() + b")")
        elif k == 4 and structs:
            stmts.append(b"println(" + structs[c.draw(len(structs) - 1)] + b"(%d).x)" % c.draw(9))
        elif k == 5:
            stmts.append(b"println(convert(" + conv_types[c.draw(len(conv_types) - 1)] + b", " + conv_values[c.draw(len(conv_values) - 1)] + b"))")
        elif k == 6 and structs:
            s = structs[c.draw(len(structs) - 1)]
            of = [s, s, b"Tuple{" + s + b", Int}", b"Union{" + s + b", Nothing}", b"Union{" + s + b", Tuple{Bool}}",
                  b"Union{" + s + b", Tuple{Union{Int, Nothing}, " + s + b"}}", b"Union{" + s + b", Type{Int}}",
                  b"Union{Type{" + s + b"}, Union{Type{Bool}, " + s + b"}}"][c.draw(7)]
            stmts.append(b"println(fieldtype(" + of + (b", 1))" if of.startswith(b"Tuple") else [b", 1))", b", :x))"][c.draw(1)]))
        elif k == 7:
            of = [b"Tuple{Int, Bool}", b"Tuple", b"Tuple{Tuple{}, Type{Int}}", b"Union{Tuple{Int, Real}, Tuple{Bool, Symbol, Any}}",
                  b"Union{Nothing, Tuple{Union{Int, Bool}, Float64}}", b"Union{Type{Int}, Tuple{Bool, Int}}",
                  b"Union{Tuple, Type{Bool}, Type{Int}}"][c.draw(6)]
            stmts.append(b"println(fieldtype(" + of + [b", 1))", b", 2))"][c.draw(1)])
        elif k == 8:
            # A type assertion that holds (#2080): against the value's own type, a union with it, or `Any`; its
            # value's type printed (Julia can't print an instance of a struct under a number type).
            v = val()
            stmts.append([b"println(typeof((" + v + b")::typeof(" + v + b")))",
                          b"println(typeof(typeassert(" + v + b", Union{typeof(" + v + b"), " + ty() + b"})))",
                          b"println(typeof((" + v + b")::Any))"][c.draw(2)])
        elif k == 9:
            # A typed local (#2080), declared with its value, alone or after the first assignment, or as
            # `x::T = v`; assigned again now and then; its value and its type printed, and what the
            # assignment gave. An inexact conversion is an `InexactError`.
            t = conv_types[c.draw(len(conv_types) - 1)]
            cv = lambda: conv_values[c.draw(len(conv_values) - 1)]
            name = b"tl%d" % len(stmts)
            body = [[b"local x::" + t + b" = " + cv()], [b"x = " + cv(), b"local x::" + t], [b"x::" + t + b" = " + cv()]][c.draw(2)]
            if c.draw(1):
                body.append(b"y = (x = " + cv() + b")")
            else:
                body.append(b"y = x")
            body.append(b"(x, typeof(x), y)")
            stmts.append(b"function " + name + b"()\n    " + b"\n    ".join(body) + b"\nend\nprintln(" + name + b"())")
        else:
            stmts.append(b"println(" + ty() + b" <: " + ty() + b" <: " + ty() + b")")
    if c.draw(4) == 0:
        # A type called, by its name or as a parameter's value (#1052), but no struct: one under a number
        # type differs from Julia (#1070, #1071).
        t = [x for x in types if x not in structs]
        v = [x for x in values if not x.startswith(b"S")]
        call = t[c.draw(len(t) - 1)], v[c.draw(len(v) - 1)]
        if c.draw(1):
            stmts.append(b"mk(T, x) = T(x)")
            stmts.append(b"println(mk(%s, %s))" % call)
        else:
            stmts.append(b"println(%s(%s))" % call)
    if c.draw(4) == 0:
        # A curly called (#2089): a tuple type of one or two element types called with a tuple, each
        # element converted to its type or the conversion's error, with a definition before it or none
        # (#2435).
        el = [b"Int", b"Float64", b"Bool", b"Real", b"Integer", b"Any", b"Union{Nothing, Int}"]
        ev = [b"1", b"0", b"2.0", b"2.5", b"true", b"nothing", b"-3"]
        k = 1 + c.draw(1)
        ts = b", ".join(el[c.draw(len(el) - 1)] for _ in range(k))
        vs = b", ".join(ev[c.draw(len(ev) - 1)] for _ in range(k))
        stmts.append(b"println(Tuple{%s}((%s,)))" % (ts, vs))
    if c.draw(3) == 0:
        stmts += cyclic_prints(c)
    if c.draw(7) == 0:
        stmts.append([b"isa(1, 3)", b"Int <: 2", b"2 <: Int", b"isa(nothing, 1.5)", b"(1, 2).x", b"nothing.y",
                      b"(S0(1)).y" if structs else b"true.z", b"fieldtype(Tuple{Int, Bool}, 3)", b"fieldtype(Int, 1)",
                      b"fieldtype(S0, 2)" if structs else b"fieldtype(Bool, 0)", b"fieldtype(3, 1)", b"fieldtype(Type{Int}, 1)",
                      b"fieldtype(Union{Int, Tuple{Bool}}, :x)", b"fieldtype(Real, 1)", b"fieldtype(Tuple, -1)",
                      b"fieldtype(Tuple{}, 1.5)", b"fieldtype(Union{Type{Int}, Type{Bool}}, :x)",
                      b"fieldtype(Union{Type{Int}, Tuple{Bool}}, 2)", b"fieldtype(Union{Type{Int}, Bool}, 1.0)",
                      b"fieldtype(Union{Type{Int}, Bool}, :x)", b"(" + val() + b")::Union{}", b"(" + val() + b")::Tuple{}", b"1::2", b"typeassert(nothing, 1.5)",
                      b"function tw()\n    local x::Int = 1\n    local x::" + [b"Int", b"Float64"][c.draw(1)] + b" = 2\n    x\nend"][c.draw(24)])
    return int.from_bytes(b"\n".join(stmts), "big")


def gen_closure_run_program(c):
    """Programs with closures to run (#1578): anonymous functions (`x -> …`, `(x, y) -> …`, typed
    parameters, `function (x) … end`) assigned to globals, a closure passed to a function, a local
    function in a `let`, a closure in a method's body and in another closure's body, a tuple of closures;
    then calls of them, printed; and calls whose callee is an expression (#1659): a closure where it
    stands, a tuple's element, a call's result, a branch's value. Each closure's type is named from Main's counter, so the order of
    statements matters to the names, which print now and then (`println(f)`, its type, in a tuple). No
    closure reads a variable of an enclosing scope (captures aren't lowered yet). Now and then the program
    ends in a call that has no method (#1661): an anonymous function called with too many arguments or
    one its typed parameter doesn't take, a local function of one or two methods (#1732) with too many,
    a struct's instance called, a call method (#1850) with an argument it doesn't take, or a value that
    isn't callable (#1801); `run` compares the exception by its name, `MethodError`. A local
    function in a `let` has a second method now and then, on the same closure type (#1732). A struct has
    a call method now and then (#1850), with or without a default."""
    small = lambda: b"%d" % c.draw(9)

    def body(params):
        p = lambda: params[c.draw(len(params) - 1)]
        forms = [p() + b" + " + small(), p() + b" * " + small() + b" - " + small(), b"div(" + p() + b", 2)",
                 b"rem(" + p() + b", 3)", b"(" + p() + b" < " + small() + b")", b"-" + p()]
        if len(params) > 1:
            forms.append(params[0] + b" - " + params[1])
        return pick(c, forms)

    def anon(name):
        k = c.draw(4)
        if k == 0:
            return name + b" = x -> " + body([b"x"])
        if k == 1:
            return name + b" = (x, y) -> " + body([b"x", b"y"])
        if k == 2:
            return name + b" = (x::Int) -> " + body([b"x"])
        if k == 3:
            return name + b" = function (x)\n    " + body([b"x"]) + b"\nend"
        return name + b" = x -> (inner = y -> " + body([b"y"]) + b"; inner(x) + 1)"

    stmts = []
    for k in range(1 + c.draw(3)):
        name = b"f%d" % k
        form = c.draw(5)
        if form <= 2:
            stmt = anon(name)
            stmts.append(stmt)
            two = b"(x, y)" in stmt
            stmts.append(b"println(" + name + b"(" + b", ".join([small()] * (2 if two else 1)) + b"))")
            if c.draw(1):
                # Printed (layer 3): its name, its type, or shown in a tuple.
                stmts.append(pick(c, [b"println(" + name + b")", b"println(typeof(" + name + b"))", b"println((" + name + b", 1))"]))
        elif form == 3:
            shown = pick(c, [b"", b"\n    println(g)", b"\n    println(typeof(g))"])
            # A second method now and then (#1732): both on the one type.
            more = b"\n    g(z, w) = " + body([b"z", b"w"]) + b"\n    println(g(" + small() + b", " + small() + b"))" if c.draw(1) else b""
            stmts.append(b"let a = " + small() + b"\n    g(z) = " + body([b"z"]) + more + b"\n    println(g(" + small() + b"))" + shown + b"\nend")
        elif form == 4:
            stmts.append(b"function h" + name + b"(a)\n    k = x -> " + body([b"x"]) + b"\n    k(a) + 1\nend")
            stmts.append(b"println(h" + name + b"(" + small() + b"))")
        else:
            stmts.append(b"function ap(f, v)\n    f(v)\nend")
            stmts.append(b"println(ap(x -> " + body([b"x"]) + b", " + small() + b"))")
    if c.draw(3) == 0:
        stmts.append(b"pair = (x -> x + 1, x -> x * 2)\nsecond = pair[2]\nprintln(second(" + small() + b"))")
    # A callee that is an expression (#1659): a closure called where it stands, an element of a tuple, a
    # call's result, a branch's value.
    for _ in range(c.draw(2)):
        k = c.draw(4)
        if k == 0:
            stmts.append(b"println((x -> " + body([b"x"]) + b")(" + small() + b"))")
        elif k == 1:
            stmts.append(b"fs = (x -> " + body([b"x"]) + b", (x, y) -> " + body([b"x", b"y"]) + b")\nprintln(fs[2](" + small() + b", " + small()
                         + b") + fs[1](" + small() + b"))")
        elif k == 2:
            stmts.append(b"mk(a) = x -> " + body([b"x"]) + b"\nprintln(mk(" + small() + b")(" + small() + b"))")
        elif k == 3:
            stmts.append(b"println((" + pick(c, [b"true", b"false"]) + b" ? (x -> " + body([b"x"]) + b") : (y -> " + body([b"y"]) + b"))("
                         + small() + b"))")
        else:
            stmts.append(b"nest() = () -> z -> " + body([b"z"]) + b"\nprintln(nest()()(" + small() + b"))")
    # A method on a struct's objects now and then (#1850), with no name, its callee read as `q`: a typed
    # or untyped parameter, a default that reads the object, the `function` form beside `(::C)(x)`, a
    # recursion through the object; then calls, printed.
    if c.draw(2) == 0:
        k = c.draw(3)
        stmts.append(b"struct C\n    k::Int\nend")
        if k == 0:
            stmts.append(b"(q::C)(x) = q.k + " + body([b"x"]))
            calls = [b"C(" + small() + b")(" + small() + b")"]
        elif k == 1:
            stmts.append(b"(q::C)(x::Int, y = " + pick(c, [small(), b"q.k", b"x + 1"]) + b") = q.k * x + y")
            calls = [b"C(" + small() + b")(" + small() + b")", b"C(" + small() + b")(" + small() + b", " + small() + b")"]
        elif k == 2:
            stmts.append(b"function (q::C)(x, y)\n    q.k + " + body([b"x", b"y"]) + b"\nend\n(::C)(x::Bool) = !x")
            calls = [b"C(" + small() + b")(" + small() + b", " + small() + b")", b"C(1)(" + pick(c, [b"true", b"false"]) + b")"]
        else:
            stmts.append(b"(q::C)(n::Int) = n <= 0 ? q.k : q(n - 1) + 1")
            calls = [b"C(" + small() + b")(" + small() + b")"]
        stmts.append(b"println(" + b", \" \", ".join(calls) + b")")
    # A call with no method (#1661), which ends the run.
    if c.draw(3) == 0:
        k = c.draw(5)
        if k == 5:
            # A call method (#1850) its argument's type doesn't match.
            stmts.append(b"struct BadC end\n(q::BadC)(x::Int) = x\nBadC()(" + small() + b".5)")
        elif k == 4:
            # A value that isn't callable, called in a method (#1801): a number's and a range's hints.
            v = pick(c, [small(), small() + b".5", b"true", b"nothing", b"(" + small() + b", 2.5)", b"1:" + small(), b":x",
                         b"\"a\"", b"'c'"])
            stmts.append(b"nc(f) = f(" + small() + b")\nnc(" + v + b")")
        elif k == 0:
            stmts.append(b"bad = x -> " + body([b"x"]) + b"\nbad(" + small() + b", " + small() + b")")
        elif k == 3:
            # A local function of one or two methods (#1732), called with three arguments: the methods
            # match different counts, so their order doesn't rest on Julia's method table (#690).
            more = b"\n    bad(z, w) = " + body([b"z", b"w"]) if c.draw(1) else b""
            stmts.append(b"let\n    bad(z) = " + body([b"z"]) + more + b"\n    bad(" + small() + b", " + small() + b", " + small() + b")\nend")
        elif k == 1:
            stmts.append(b"bad = (x::Int) -> " + body([b"x"]) + b"\nbad(" + small() + b".5)")
        else:
            stmts.append(b"struct Bad end\nBad()(" + small() + b")")
    stmts.append(b"nothing")
    return int.from_bytes(b"\n".join(stmts) + b"\n", "big")


def gen_lower_run_program(c):
    """For lowering's runs: a quarter programs with definitions (`gen_def_run_program`), a quarter with
    closures (`gen_closure_run_program`, #1578), the rest M5's."""
    k = c.draw(3)
    if k == 0:
        return gen_def_run_program(c)
    if k == 1:
        return gen_closure_run_program(c)
    return gen_m5_run_program(c)


def gen_scope_known(c):
    """Which of x, y, z and i are globals before the TLE, as a bitmask (#334)."""
    return c.draw(15)


def gen_scope_tle(c):
    """One top-level expression over M5's scope constructs (#334): assignments, compound ones, reads,
    `local` and `global` (with and without values), destructuring (`a, b = v`, nested, and after
    `local` or `global`, #378), `let` (no, one or two bindings), `for` (one or two specs, over `1:2`, some
    `outer`, #338),
    `while false`, `if` and `begin`, nested, and powers by a negative literal, calls of `literal_pow` whose
    base assigns (#940). Loops end, so that Julia's include does."""
    name = lambda: [b"x", b"y", b"z", b"i"][c.draw(3)]
    expr = lambda: [name(), b"1", name() + b" + 1", b"(" + name() + b" = 1)^-1"][c.draw(3)]

    def block(depth):
        return b"\n".join(stmt(depth) for _ in range(c.draw(2)))

    def pattern():
        return [name() + b", " + name(), b"(" + name() + b", (" + name() + b", " + name() + b"))", name() + b","][c.draw(2)]

    def stmt(depth):
        k = c.draw(10) if depth > 0 else c.draw(4)
        if k == 0:
            if c.draw(3) == 0:
                # Now and then from a tuple literal, short of the pattern too (Julia's syntax error).
                rhs = [expr(), b"(" + expr() + b",)", b"(1, 2)"][c.draw(2)]
                return pattern() + b" = " + rhs
            return name() + b" = " + expr()
        if k == 1:
            return name() + [b" += 1", b" ^= -1"][c.draw(1)]
        if k == 2:
            return name()
        if k == 3:
            return b"local " + [name(), name() + b" = " + expr(), name() + b", " + name(), pattern() + b" = " + expr(), name() + b" ^= -1"][c.draw(4)]
        if k == 4:
            return b"global " + [name(), name() + b" = " + expr(), pattern() + b" = " + expr(), name() + b" ^= -1"][c.draw(3)]
        if k == 5:
            binds = [b"", b" " + name(), b" " + name() + b" = " + expr(), b" " + name() + b" = " + expr() + b", " + name()][c.draw(3)]
            return b"let" + binds + b"\n" + block(depth - 1) + b"\nend"
        if k == 6:
            spec_var = [b"", b"outer "][c.draw(1) if c.draw(2) == 0 else 0] + name()
            if c.draw(3) == 0:
                spec_var = b"(" + name() + b", " + name() + b")"
            specs = spec_var + b" = 1:2" + ([b"", b", " + name() + b" = 1:2"][c.draw(1)])
            return b"for " + specs + b"\n" + block(depth - 1) + b"\nend"
        if k == 7:
            return b"while false\n" + block(depth - 1) + b"\nend"
        if k == 8:
            return b"if true\n" + block(depth - 1) + b"\nelse\n" + block(depth - 1) + b"\nend"
        return b"begin\n" + block(depth - 1) + b"\nend"

    return int.from_bytes(stmt(1 + c.draw(2)), "big")


GENERATORS = {
    "scopeknown": gen_scope_known,
    "scopetle": gen_scope_tle,
    "typerun": gen_type_run_program,
    "lowerrun": gen_lower_run_program,
}

CRATE = {
    "driver": f"//{crate_path('lower')}/driver:lower_driver_unproved",
    "binary": f"bazel-bin/{crate_path('lower')}/driver/lower_driver_unproved",
    "ops": {
        "scopes": ["scopeknown", "scopetle"],
        "run": ["lowerrun"],
        # The same programs run by the machine (#921): the other evaluator, which agrees.
        "mrun": ["lowerrun"],
        "types": ["typerun"],
    },
}
