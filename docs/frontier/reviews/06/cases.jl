# The probe corpus for RFC 06's experiment.
#
# Each case is a small Julia program whose printed output depends (or, for controls, does not depend)
# on `Base._return_type`. Cases are built from a tiny expression language so that the same case can be
# printed as Julia source (for the reference) and read by `model.jl` (the stage 1 rules), without
# parsing Julia.
#
# Run everything with `run.jl`. This file only describes the cases.

# ---- The expression language

abstract type E end
struct X <: E end                          # the element variable `x`
struct P <: E; i::Int; end                 # parameter `a<i>` of a user method
struct V <: E end                          # the variable `v` a `Let` binds
struct Y <: E end                          # the loop variable `y` a `Loop` carries
struct G <: E; name::Symbol; end           # a global variable
struct Lit <: E; v::Any; end               # a literal: 1, 2.0, true, nothing
struct Op <: E; f::Symbol; args::Vector{E}; end    # a builtin or Base operation
struct Call <: E; fn::Symbol; args::Vector{E}; end # a call of a user function
struct If <: E; c::E; a::E; b::E; end      # `c ? a : b`
struct Tup <: E; args::Vector{E}; end      # `(a, b, ...)`
struct Err <: E end                        # `error()`
struct AnyOf <: E; e::E; end               # `Any[e][1]`: the value, typed `Any`
struct Loop <: E; init::E; n::Int; step::E; end    # `y = init; for i in 1:n; y = step; end; y`
struct Let <: E; e::E; body::E; end        # `v = e; body`
struct TypeLit <: E; t::Any; end           # a type written as a value: `Int64`

# A user function: its name and its methods, each a tuple of argument types (`Any` for untyped) and a
# body over `P(1)`, `P(2)`, ...
struct Method_; sig::Vector{Any}; body::E; end
struct UFun; name::Symbol; methods::Vector{Method_}; end

# Globals the program defines first: name, value expression, and whether it is `const`.
struct Global_; name::Symbol; value::String; isconst::Bool; end

# The collection form.
#   :comp     [body for x in input]
#   :map      map(x -> body, input)
#   :bcast    (x -> body).(input)
#   :filter   [body for x in input if pred]        (pred is an E over X)
#   :set      Set(body for x in input)
#   :findall  findall(x -> body, input)            (body is the predicate)
#   :unique   unique(body for x in input if pred)
#   :maptype  map(T, input)                         (body is a TypeLit)
#   :raw      the program is `src` verbatim; the model is told the answer kind by `kind`
Base.@kwdef struct Case
    id::String
    group::String
    form::Symbol = :comp
    input::String = "Int[]"          # Julia source of the iterator
    eltype::Any = Int64              # its element type, as the model sees it
    body::Union{E,Nothing} = nothing
    pred::Union{E,Nothing} = nothing
    funs::Vector{UFun} = UFun[]
    globals::Vector{Global_} = Global_[]
    src::String = ""                 # for :raw
    kind::Symbol = :default_eltype   # :default_eltype, :promote_op, :control, :raw
    note::String = ""
end

# ---- Printing a case as Julia source

jl(::X) = "x"
jl(p::P) = "a$(p.i)"
jl(::V) = "v"
jl(::Y) = "y"
jl(g::G) = string(g.name)
jl(l::Lit) = l.v === nothing ? "nothing" : repr(l.v)
jl(t::TypeLit) = string(t.t)
function jl(o::Op)
    a = map(jl, o.args)
    o.f === :neg && return "(-$(a[1]))"
    o.f === :isa && return "($(a[1]) isa $(a[2]))"
    o.f in (:+, :-, :*, :/, :>, :(==)) && return "($(a[1]) $(o.f) $(a[2]))"
    return "$(o.f)($(join(a, ", ")))"
end
jl(c::Call) = "$(c.fn)($(join(map(jl, c.args), ", ")))"
jl(i::If) = "($(jl(i.c)) ? $(jl(i.a)) : $(jl(i.b)))"
jl(t::Tup) = length(t.args) == 1 ? "($(jl(t.args[1])),)" : "($(join(map(jl, t.args), ", ")))"
jl(::Err) = "error()"
jl(a::AnyOf) = "Any[$(jl(a.e))][1]"
jl(l::Loop) = "(y = $(jl(l.init)); for i in 1:$(l.n); y = $(jl(l.step)); end; y)"
jl(l::Let) = "(v = $(jl(l.e)); $(jl(l.body)))"

function jl(m::Method_, name::Symbol)
    params = [s === Any ? "a$i" : "a$i::$s" for (i, s) in enumerate(m.sig)]
    "$(name)($(join(params, ", "))) = $(jl(m.body))"
end

function program(c::Case)
    c.form === :raw && return c.src
    io = IOBuffer()
    for g in c.globals
        println(io, g.isconst ? "const " : "", g.name, " = ", g.value)
    end
    for f in c.funs, m in f.methods
        println(io, jl(m, f.name))
    end
    b = c.body === nothing ? "" : jl(c.body)
    expr = if c.form === :comp
        "[$b for x in $(c.input)]"
    elseif c.form === :map
        "map(x -> $b, $(c.input))"
    elseif c.form === :bcast
        "(x -> $b).($(c.input))"
    elseif c.form === :filter
        "[$b for x in $(c.input) if $(jl(c.pred))]"
    elseif c.form === :set
        "Set($b for x in $(c.input))"
    elseif c.form === :findall
        "findall(x -> $b, $(c.input))"
    elseif c.form === :unique
        "unique($b for x in $(c.input) if $(jl(c.pred)))"
    elseif c.form === :maptype
        "map($b, $(c.input))"
    else
        error("form $(c.form)")
    end
    println(io, "println(", expr, ")")
    String(take!(io))
end

# ---- The cases

const one_ = Lit(1)
const flt = Lit(2.0)
gt0(e) = Op(:>, E[e, Lit(0)])

# Group A: bodies over `x`, each for three element types, as `[body for x in T[]]`.
const A_BODIES = Pair{String,E}[
    "identity"         => X(),
    "plus1"            => Op(:+, E[X(), one_]),
    "times2.0"         => Op(:*, E[X(), flt]),
    "div2"             => Op(:/, E[X(), Lit(2)]),
    "gt0"              => gt0(X()),
    "neg"              => Op(:neg, E[X()]),
    "const1"           => one_,
    "nothing"          => Lit(nothing),
    "tuple1"           => Tup(E[X()]),
    "tuple2"           => Tup(E[X(), Op(:+, E[X(), Lit(1.0)])]),
    "branch-int-float" => If(gt0(X()), one_, flt),
    "branch-x-nothing" => If(gt0(X()), X(), Lit(nothing)),
    "branch-int-error" => If(gt0(X()), one_, Err()),
    "error"            => Err(),
    "tuple-of-union-nothing" => Tup(E[If(gt0(X()), Lit(nothing), X())]),
    "tuple-of-union-num"     => Tup(E[If(gt0(X()), one_, flt), X()]),
    "isa-branch"       => If(Op(:isa, E[X(), TypeLit(Int64)]), one_, flt),
    "typeof"           => Op(:typeof, E[X()]),
    "branch-tuple-lengths" => If(gt0(X()), Tup(E[X()]), Tup(E[X(), X()])),
    "anyof"            => AnyOf(X()),
    "anyof-plus1"      => Op(:+, E[AnyOf(X()), one_]),
    "loop-plus-x"      => Loop(X(), 3, Op(:+, E[Y(), X()])),
    "loop-times1.5"    => Loop(X(), 3, Op(:*, E[Y(), Lit(1.5)])),
    "ifelse"           => Op(:ifelse, E[gt0(X()), one_, flt]),
    "branch-4-types"   => If(Op(:(==), E[X(), one_]), one_,
                            If(Op(:(==), E[X(), Lit(2)]), flt,
                               If(Op(:(==), E[X(), Lit(3)]), Lit(true), Lit(nothing)))),
    "const-condition"  => If(Op(:>, E[one_, Lit(0)]), one_, flt),
    "let-narrow-isa"   => Let(If(gt0(X()), X(), Lit(1.5)),
                              If(Op(:isa, E[V(), TypeLit(Int64)]), V(), Lit(0))),
    "nested-tuple-3"   => Tup(E[X(), Tup(E[X(), Tup(E[X()])])]),
    "nested-tuple-5"   => Tup(E[Tup(E[Tup(E[Tup(E[Tup(E[X()])])])])]),
]

const A_INPUTS = [("Int[]", Int64), ("Float64[]", Float64), ("Bool[]", Bool)]

function group_a()
    cs = Case[]
    for (name, body) in A_BODIES, (inp, T) in A_INPUTS
        push!(cs, Case(id = "A-$name-$T", group = "A", input = inp, eltype = T, body = body))
    end
    cs
end

# Group B: user functions.
ret(v) = Lit(v)
const SIGS4 = Any[Int64, Float64, Bool, String]

function group_b()
    cs = Case[]
    # B1: one method, concrete argument.
    push!(cs, Case(id = "B-one-method-concrete", group = "B",
        funs = [UFun(:f, [Method_(Any[Int64], Op(:+, E[P(1), one_]))])],
        body = Call(:f, E[X()])))
    # B2: two methods, concrete argument: only one applies.
    push!(cs, Case(id = "B-two-methods-concrete", group = "B",
        funs = [UFun(:f, [Method_(Any[Int64], ret(1)), Method_(Any[Float64], ret(2.0))])],
        body = Call(:f, E[X()])))
    # B3: the same two methods with an `Any` argument: both may apply.
    push!(cs, Case(id = "B-two-methods-any", group = "B",
        funs = [UFun(:f, [Method_(Any[Int64], ret(1)), Method_(Any[Float64], ret(2.0))])],
        body = Call(:f, E[AnyOf(X())])))
    # B4: k = 1..5 methods, all returning 1, called with an `Any` argument (max_methods = 3).
    for k in 1:4
        push!(cs, Case(id = "B-$k-methods-any-same-return", group = "B",
            funs = [UFun(:f, [Method_(Any[SIGS4[i]], ret(1)) for i in 1:k])],
            body = Call(:f, E[AnyOf(X())])))
    end
    # B5: three methods with three return types, `Any` argument.
    push!(cs, Case(id = "B-3-methods-any-3-returns", group = "B",
        funs = [UFun(:f, [Method_(Any[Int64], ret(1)), Method_(Any[Float64], ret(2.0)),
                          Method_(Any[Bool], ret(true))])],
        body = Call(:f, E[AnyOf(X())])))
    # B6: union splitting at 4 and past 4 (max_union_splitting = 4).
    ints = Any[Int8, Int16, Int32, Int64, UInt8]
    for k in (4, 5)
        sel = foldr((i, acc) -> If(Op(:(==), E[X(), Lit(i)]), Op(Symbol(ints[i]), E[Lit(1)]), acc),
                    1:k-1; init = Op(Symbol(ints[k]), E[Lit(1)]))
        push!(cs, Case(id = "B-union-split-$k", group = "B",
            funs = [UFun(:g, [Method_(Any[ints[i]], ret(1)) for i in 1:5])],
            body = Call(:g, E[sel])))
    end
    # B7: recursion.
    push!(cs, Case(id = "B-recursion-countdown", group = "B",
        funs = [UFun(:r, [Method_(Any[Any], If(Op(:(==), E[P(1), Lit(0)]), Lit(0),
                                               Call(:r, E[Op(:-, E[P(1), one_])])))])],
        body = Call(:r, E[X()])))
    for n in (1, 3)
        push!(cs, Case(id = "B-recursion-nest-$n", group = "B",
            funs = [UFun(:nest, [Method_(Any[Any, Any], If(Op(:(==), E[P(2), Lit(0)]), P(1),
                                    Call(:nest, E[Tup(E[P(1)]), Op(:-, E[P(2), one_])])))])],
            body = Call(:nest, E[X(), Lit(n)])))
    end
    push!(cs, Case(id = "B-recursion-halve", group = "B",
        funs = [UFun(:s, [Method_(Any[Any, Any], If(Op(:(==), E[P(2), Lit(0)]), P(1),
                                 Call(:s, E[Op(:/, E[P(1), Lit(2)]), Op(:-, E[P(2), one_])])))])],
        body = Call(:s, E[X(), Lit(3)])))
    # B8: constant propagation into a call.
    push!(cs, Case(id = "B-const-prop-call", group = "B",
        funs = [UFun(:g, [Method_(Any[Any], If(gt0(P(1)), one_, flt))])],
        body = Call(:g, E[Lit(1)])))
    # B9: two single-method functions, concrete.
    push!(cs, Case(id = "B-chain-concrete", group = "B",
        funs = [UFun(:g, [Method_(Any[Any], Op(:+, E[P(1), one_]))]),
                UFun(:f, [Method_(Any[Any], Op(:*, E[Call(:g, E[P(1)]), Lit(2)]))])],
        body = Call(:f, E[X()])))
    # B10: a union-typed argument to a function that narrows with `isa`.
    push!(cs, Case(id = "B-union-arg-narrow", group = "B",
        funs = [UFun(:g, [Method_(Any[Any], If(Op(:isa, E[P(1), TypeLit(Int64)]), P(1), Lit(0)))])],
        body = Call(:g, E[If(gt0(X()), X(), Lit(1.5))])))
    # B11: a union result used in arithmetic (union splitting of `+`).
    push!(cs, Case(id = "B-union-result-plus", group = "B",
        funs = [UFun(:g, [Method_(Any[Any], If(gt0(P(1)), one_, flt))])],
        body = Op(:+, E[Call(:g, E[X()]), one_])))
    # B12: no method applies (a MethodError on every element).
    push!(cs, Case(id = "B-no-method", group = "B",
        funs = [UFun(:f, [Method_(Any[String], ret(1))])],
        body = Call(:f, E[X()])))
    # B6b (added after the first run): a single union argument is split whatever its length, since
    # `unionsplitcost` leaves the largest union out of the product (`Compiler/src/typeutils.jl:311-336`).
    # The limit of 4 bites with two union arguments: cost 2*2 = 4 splits, 2*3 = 6 doesn't.
    for (k, u) in ((4, "x == 1 ? 1 : 2.0"), (6, "x == 1 ? 1 : x == 2 ? 2.0 : true"))
        push!(cs, Case(id = "B-union-split-two-args-cost-$k", group = "B", form = :raw, kind = :raw, src = """
            g2(a::Int8, b) = 1; g2(a::Int16, b) = 1; g2(a::Int32, b) = 1; g2(a::Int64, b) = 1
            u4(x) = x == 1 ? Int8(1) : x == 2 ? Int16(1) : x == 3 ? Int32(1) : Int64(1)
            ub(x) = $u
            println([g2(u4(x), ub(x)) for x in Int[]])
            """, note = "added after the first run"))
    end
    # B13: the RFC's fourth-method row, in one process (a raw program).
    push!(cs, Case(id = "B-fourth-method-flip", group = "B", form = :raw, kind = :raw, src = """
        f(x::Int)=1; f(x::Float64)=2; f(x::Bool)=3
        h(x)=f(Any[x][1])
        println(map(h, Int[]))
        f(x::String)=4
        println(map(h, Int[]))
        """, note = "RFC row: Int64[] then Any[]"))
    # B14: @max_methods 1 in Main.
    push!(cs, Case(id = "B-max-methods-1", group = "B", form = :raw, kind = :raw, src = """
        Base.Experimental.@max_methods 1
        f(x::Int)=1; f(x::Float64)=2
        h(x)=f(Any[x][1])
        println(map(h, Int[]))
        """, note = "per-module limit changes the answer"))
    cs
end

# Group C: iterators and collection forms.
function group_c()
    br = If(gt0(X()), one_, flt)
    cs = Case[
        Case(id = "C-map-plus1", group = "C", form = :map, body = Op(:+, E[X(), one_])),
        Case(id = "C-map-error", group = "C", form = :map, body = Err()),
        Case(id = "C-range-plus1", group = "C", input = "1:0", body = Op(:+, E[X(), one_])),
        Case(id = "C-filter-identity", group = "C", form = :filter, input = "[1, 2]",
             body = X(), pred = Op(:>, E[X(), Lit(5)])),
        Case(id = "C-filter-branch", group = "C", form = :filter, input = "[1, 2]",
             body = br, pred = Op(:>, E[X(), Lit(5)])),
        Case(id = "C-filter-pred-error", group = "C", form = :filter, input = "Int[]",
             body = X(), pred = Err()),
        Case(id = "C-bcast-branch", group = "C", form = :bcast, body = br),
        Case(id = "C-bcast-plus-float", group = "C", form = :raw, kind = :raw,
             src = "println(Int[] .+ 1.0)\n"),
        Case(id = "C-bcast-typeof", group = "C", form = :raw, kind = :raw,
             src = "println(typeof.(Int[]))\n",
             note = "added after the first run: the output depends on --compile"),
        Case(id = "C-product", group = "C", form = :raw, kind = :raw,
             src = "println([x + y for x in Int[], y in Float64[]])\n",
             note = "Iterators.product; eltype Tuple{Int64,Float64}, body +"),
        Case(id = "C-flatten", group = "C", form = :raw, kind = :raw,
             src = "println([y for x in Int[] for y in 1:x])\n",
             note = "Iterators.flatten; inner eltype Int64"),
        Case(id = "C-maptype-Float64", group = "C", form = :maptype, body = TypeLit(Float64)),
        Case(id = "C-maptype-Complex", group = "C", form = :maptype, body = TypeLit(Complex)),
        Case(id = "C-empty-tuple-iter", group = "C", input = "()", eltype = Union{}, body = X()),
        Case(id = "C-set-plus1", group = "C", form = :set, body = Op(:+, E[X(), one_])),
        Case(id = "C-dict", group = "C", form = :raw, kind = :raw,
             src = "println(Dict(x => x * 2.0 for x in Int[]))\n",
             note = "pairs Int64 => Float64"),
        Case(id = "C-findall-empty-result", group = "C", form = :findall, input = "[1, 2]",
             body = Op(:>, E[X(), Lit(5)]), note = "non-empty input"),
        Case(id = "C-unique-empty-result", group = "C", form = :unique, input = "[1, 2]",
             body = X(), pred = Op(:>, E[X(), Lit(5)]), note = "non-empty input"),
        Case(id = "C-zip-destructure", group = "C", form = :raw, kind = :raw,
             src = "println([(a, b) for (a, b) in zip(Int[], Float64[])])\n",
             note = "indexed_iterate on Tuple{Int64,Float64}"),
        Case(id = "C-anyvec-plus1", group = "C", input = "Any[]", eltype = Any,
             body = Op(:+, E[X(), one_]), note = "M8's Vector{Any} as input"),
        Case(id = "C-anyvec-const", group = "C", input = "Any[]", eltype = Any, body = one_),
        Case(id = "C-anyvec-identity", group = "C", input = "Any[]", eltype = Any, body = X()),
        Case(id = "C-global-nonconst", group = "C", globals = [Global_(:k, "1", false)],
             body = Op(:+, E[X(), G(:k)]), note = "top-level script global"),
        Case(id = "C-global-const", group = "C", globals = [Global_(:k, "1", true)],
             body = Op(:+, E[X(), G(:k)])),
        # Controls: no inference reaches the output.
        Case(id = "C-control-tuple-map", group = "C", form = :raw, kind = :control,
             src = "println(map(x -> x + 1, ()))\n"),
        Case(id = "C-control-zip-collect", group = "C", form = :raw, kind = :control,
             src = "println(collect(zip(Int[], Float64[])))\n", note = "HasEltype"),
        Case(id = "C-control-filter", group = "C", form = :raw, kind = :control,
             src = "println(filter(x -> x > 5, [1, 2]))\n"),
        Case(id = "C-control-nonempty-branch", group = "C", form = :raw, kind = :control,
             src = "println([x > 1 ? 1 : 2.0 for x in [1, 2]])\n", note = "values decide"),
        Case(id = "C-control-nonempty-anyvec", group = "C", form = :raw, kind = :control,
             src = "println([x for x in Any[1, 2]])\n", note = "values decide"),
    ]
    cs
end

# Group D: non-empty results that inference decides (`promote_op` sites), and controls.
function group_d()
    Case[
        Case(id = "D-accumulate-branch", group = "D", form = :raw, kind = :promote_op,
             src = "println(accumulate((a, b) -> a > 1 ? 1.5 : a + b, [1, 2]))\n"),
        Case(id = "D-cumsum-any", group = "D", form = :raw, kind = :promote_op,
             src = "println(cumsum(Any[1, 2]))\n"),
        Case(id = "D-cumsum-real", group = "D", form = :raw, kind = :promote_op,
             src = "println(cumsum(Real[1, 2.0]))\n"),
        Case(id = "D-cumsum-int8", group = "D", form = :raw, kind = :promote_op,
             src = "println(cumsum(Int8[100, 100]))\n"),
        Case(id = "D-cumprod-int", group = "D", form = :raw, kind = :promote_op,
             src = "println(cumprod([1, 2, 3]))\n"),
        Case(id = "D-accumulate-real", group = "D", form = :raw, kind = :promote_op,
             src = "println(accumulate((a, b) -> a + b, Real[1, 2]))\n"),
        Case(id = "D-findmax-dims-empty", group = "D", form = :raw, kind = :promote_op,
             src = "println(findmax(x -> x > 2 ? 1 : 2.0, zeros(Int, 2, 0); dims = 1)[1])\n",
             note = "added after the first run: promote_op is reached only for an empty A"),
        Case(id = "D-eachslice-eltype", group = "D", form = :raw, kind = :promote_op,
             src = "println(eltype(eachslice([1 2; 3 4]; dims = 1)))\n"),
        Case(id = "D-promote-op-direct", group = "D", form = :raw, kind = :promote_op,
             src = "println(Base.promote_op(x -> x > 0 ? 1 : 2.0, Int))\n",
             note = "raw union: no promote_typejoin_union"),
        Case(id = "D-control-findmax-dims", group = "D", form = :raw, kind = :control,
             src = "println(findmax(x -> x > 2 ? 1 : 2.0, [1 2; 3 4]; dims = 1)[1])\n",
             note = "non-empty A: values decide"),
        Case(id = "D-control-map!", group = "D", form = :raw, kind = :control,
             src = "println(map!(x -> x + 1, similar([1, 2]), [1, 2]))\n"),
        Case(id = "D-control-sum-dims", group = "D", form = :raw, kind = :control,
             src = "println(sum([1 2; 3 4]; dims = 1))\n"),
    ]
end

# Group E: the world `return_type` runs in.
function group_e()
    Case[
        Case(id = "E-world-old-vs-new", group = "E", form = :raw, kind = :raw, src = """
            f(x::Int)=1; f(x::Float64)=2; f(x::Bool)=3
            h(x)=f(Any[x][1])
            function run()
                @eval f(x::String)=4
                println(map(h, Int[]))                          # this frame's (older) world
                println(Base.invokelatest(() -> map(h, Int[]))) # the latest world
            end
            run()
            """, note = "same empty map, two worlds"),
    ]
end

all_cases() = vcat(group_a(), group_b(), group_c(), group_d(), group_e())
