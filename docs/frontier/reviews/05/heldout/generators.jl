# Random queries where the known bugs of Julia's `<:` are, held out from the model (RFC 05).
#   julia +1.14.0-rc1 --startup-file=no heldout/generators.jl <generator> <seed> <count> [switch...]
# Switches of model.jl named after the count are turned off, so that `model` columns show an alternative;
# `proposed` stands for all that RFC 05 proposes to turn off.
# For each query: the right answer by an oracle that doesn't use the search under test, this Julia's `<:`,
# the model's, and what `verdict` says with a budget of 100,000 steps. Generators:
#   tuples   tuples of unions and Varargs against unions of such tuples (bugs 540 and 579)
#   kinds    `Type{T}` in tuples against unions of kinds (598)
#   meets    a variable's bound met with a variable that leaves scope (915)
#   bounds   two or three variables whose bounds mention each other (926)
#   respell  a variable pinned by two equal bounds that are different objects (identity)
# `tuples` and `kinds` are julia-1.14-patches' `against-verne.jl`: the oracle is Verne's proved
# `is_subtype`, through the driver binary that DRIVER names. `meets` is its `915` oracle. The oracle of
# `meets` and `bounds` looks for a witness in a pool of closed types; `respell` asks about an equal closed type.
using Random
isdefined(@__MODULE__, :SubModel) || include(joinpath(@__DIR__, "..", "model.jl"))
using .SubModel
Base.Experimental.@compiler_options compile=min optimize=0 infer=false       # this file runs once: interpret it (the model is compiled)
const GEN, SEED, COUNT = ARGS[1], parse(Int, ARGS[2]), parse(Int, ARGS[3])
Random.seed!(SEED)
for k in (ARGS[4:end] == ["proposed"] ? string.(PROPOSED) : ARGS[4:end])
    haskey(FEATURES, Symbol(k)) || error("no switch $k")
    FEATURES[Symbol(k)] = false
end

# ---- tuples and kinds: a type with the program of bytes that builds it (tools/julia/difftest/types.jl)
struct P; t::Any; b::Vector{UInt8}; end
const LEAVES = Any[Int64,Int8,Float64,Bool,Nothing,Real,Integer,Signed,Any]
leaf(i) = P(LEAVES[i], [UInt8(i - 1)])
bytes(ps) = reduce(vcat, (p.b for p in ps); init = UInt8[])
un(ps) = length(ps) == 1 ? ps[1] : P(Union{(p.t for p in ps)...}, [bytes(ps); 0x10 + UInt8(length(ps))])
tup(ps) = P(Tuple{(p.t for p in ps)...}, [bytes(ps); 0x20 + UInt8(length(ps))])
tva(ps, v) = P(Tuple{(p.t for p in ps)...,Vararg{v.t}}, [bytes(ps); v.b; 0x30 + UInt8(length(ps))])
const KIND = [P(DataType, [0x0b]), P(Union, [0x0c]), P(UnionAll, [0x0d]), P(Core.TypeofBottom, [0x0f])]
typ(p) = P(Type{p.t}, [p.b; 0x40])
kel() = (r = rand(); r < 0.6 ? typ(leaf(rand((1, 2, 6, 9)))) : r < 0.8 ? leaf(rand(1:2)) : rand(KIND))
knear(x) = (r = rand(); r < 0.2 ? x : r < 0.3 ? leaf(9) : r < 0.65 ? rand(KIND) : un(KIND[randperm(3)[1:2]]))
kpair() = (X = [kel() for _ in 1:rand(1:2)]; (tup(X), un([tup([knear(x) for x in X]) for _ in 1:rand(2:4)])))
small() = un([leaf(i) for i in randperm(4)[1:rand(1:3)]])
wide() = (r = rand(); r < 0.1 ? leaf(9) : r < 0.2 ? leaf(rand(6:8)) : small())
near(x) = rand() < 0.35 ? x : wide()
el() = rand() < 0.15 ? tup([small() for _ in 1:rand(1:2)]) : small()
function tpair()
    n = rand(0:3); X = [el() for _ in 1:n]
    v = n < 4 && (n == 0 || rand() < 0.4) ? (n > 0 && rand() < 0.5 ? X[end] : el()) : nothing
    x = v === nothing ? tup(X) : tva(X, v)
    at(i) = i <= n ? X[i] : v === nothing ? el() : v
    y = un([begin
        m = v === nothing ? n : rand(0:3); Y = [near(at(i)) for i in 1:m]
        v !== nothing && rand() < 0.6 ? tva(Y, near(at(m + 1))) : tup(Y)
    end for _ in 1:rand(2:4)])
    x, y
end
function by_driver(f)
    ps = [f() for _ in 1:COUNT]
    out = readlines(pipeline(IOBuffer(join("sub $(bytes2hex([x.b; y.b]))\n" for (x, y) in ps)), `$(ENV["DRIVER"])`))
    length(out) == COUNT && all(in(("true", "false")), out) || error("the driver answered $(length(out)) of $COUNT")
    [(x.t, y.t, o == "true") for ((x, y), o) in zip(ps, out)]
end

# ---- meets: Tuple{F(S), G(S), ...} where S<:UB, against a closed left side with no union at the top of an element
const L4 = Any[Int, Float64, String, Char]
const POOL = unique(Any[Any, Real, Integer, Number, AbstractString, (Union{L4[[i for i in 1:4 if m >> (i-1) & 1 == 1]]...} for m in 1:15)...,
    (Union{t,a} for a in (Real, Integer, Number, AbstractString) for t in L4)..., Union{Real,AbstractString}, Union{Integer,AbstractString}])
function build(kind::Int, @nospecialize(t))
    kind == 1 && return (W = TypeVar(:W, t, Any); UnionAll(W, Ref{W}))
    kind == 2 && return (W = TypeVar(:W, Union{}, t); UnionAll(W, Ref{W}))
    kind == 3 ? Ref{t} : kind == 4 ? Ref{Ref{t}} : kind == 5 ? Pair{t,Int} : t
end
const PATS = [(1, 1), (2, 2), (3, 3), (3, 1), (3, 2), (4, 4), (5, 5), (6, 6)]
function meet_query()
    ps = [rand(PATS) for _ in 1:rand(2:3)]
    a = Tuple{Any[build(p[1], p[1] == 6 ? rand(L4) : rand(POOL)) for p in ps]...}
    ub = rand(POOL); S = TypeVar(:S, Union{}, ub)
    y = UnionAll(S, Tuple{Any[build(p[2], S) for p in ps]...})
    plain = count(p -> p[2] == 6, ps)
    diagonal = plain > 1 && !any(p -> p[2] in (3, 4, 5), ps)     # then S must be concrete
    right = plain == 0 && a <: Tuple{Any[build(p[2], Union{}) for p in ps]...}
    for s in POOL
        right && break
        right = s <: ub && (!diagonal || isconcretetype(s)) && a <: Tuple{Any[build(p[2], s) for p in ps]...}
    end
    a, y, right
end

# ---- bounds: `where` clauses whose bounds mention each other, every variable used invariantly or once
const B3 = Any[Int, Float64, String]
const BPOOL = unique(Any[Any, Real, Number, (Union{B3[[i for i in 1:3 if m >> (i-1) & 1 == 1]]...} for m in 1:7)..., (Ref{t} for t in B3)...])
sub1(t, v, x) = t isa TypeVar ? (t === v ? x : t) : t isa Union ? Union{sub1(t.a, v, x),sub1(t.b, v, x)} : t
function bound_query()
    n = rand(2:3)
    vs = TypeVar[]
    for i in 1:n
        r = rand()
        lb = r < 0.5 || isempty(vs) ? (rand() < 0.75 ? Union{} : rand(B3)) : rand(vs)
        ub = rand() < 0.6 && !isempty(vs) && lb === Union{} ? (rand() < 0.5 ? rand(vs) : Union{rand(vs),rand(B3)}) : rand(BPOOL)
        push!(vs, TypeVar(Symbol(:T, i), lb, ub))
    end
    uses = [rand((:inv, :inv, :once)) for _ in 1:n]
    order = shuffle(1:n)
    y = Tuple{(uses[i] === :inv ? Ref{vs[i]} : vs[i] for i in order)...}
    for v in reverse(vs); y = UnionAll(v, y); end
    x = Tuple{(uses[i] === :inv ? Ref{rand(BPOOL)} : rand(B3) for i in order)...}
    # a witness: an invariant use fixes its variable; a covariant one lets it be anything above the argument
    pools = Any[]
    for i in 1:n
        a = x.parameters[findfirst(==(i), order)]
        push!(pools, uses[i] === :inv ? Any[a.parameters[1]] : unique(Any[t for t in Any[a; BPOOL; Any[Union{p,q} for p in BPOOL for q in B3]] if a <: t]))
    end
    right = false
    for w in Iterators.product(pools...)
        val(t) = (for i in 1:n; t = sub1(t, vs[i], w[i]); end; t)
        right = all(i -> val(vs[i].lb) <: w[i] && w[i] <: val(vs[i].ub), 1:n)
        right && break
    end
    x, y, right
end

# ---- respell: a variable pinned by two equal bounds that are different objects, against the closed type
# that it equals. (Julia's type cache keeps the first spelling of each applied type, so a run holds one
# spelling of each: always the one with two objects.)
const L8 = Any[Int8, Int16, Int32, Int, Float64, String, Char, Bool, Symbol]
fresh(t) = t isa Union ? Union{t.a,t.b} : t
function respell_query()
    u = Union{shuffle(L8)[1:rand(1:4)]...}
    W = TypeVar(:W, u, fresh(u))
    k = rand(1:4)
    x = k == 1 ? Ref{UnionAll(W, Ref{Ref{W}})} : k == 2 ? Tuple{Ref{UnionAll(W, Ref{Ref{W}})},Int} :
        k == 3 ? Ref{UnionAll(W, Pair{Ref{W},Int})} : Tuple{Ref{Ref{u}},Ref{UnionAll(W, Ref{Ref{W}})}}
    closed = k == 1 ? Ref{Ref{Ref{u}}} : k == 2 ? Tuple{Ref{Ref{Ref{u}}},Int} : k == 3 ? Ref{Pair{Ref{u},Int}} : Tuple{Ref{Ref{u}},Ref{Ref{Ref{u}}}}
    S = TypeVar(:S, Union{}, rand(Any[Any, Any, Ref, Integer]))
    q = rand(1:3)
    y = q == 1 ? UnionAll(S, k == 1 ? Ref{Ref{S}} : k == 2 ? Tuple{Ref{Ref{S}},Int} : k == 3 ? Ref{Pair{S,Int}} : Tuple{S,Ref{Ref{S}}}) :
        q == 2 ? UnionAll(S, k == 1 ? Ref{Ref{Ref{S}}} : k == 2 ? Tuple{Ref{Ref{Ref{S}}},Int} : k == 3 ? Ref{Pair{Ref{S},Int}} : Tuple{Ref{Ref{S}},Ref{Ref{Ref{S}}}}) :
                 UnionAll(S, k == 1 ? Ref{S} : k == 2 ? Tuple{Ref{S},Int} : k == 3 ? Ref{S} : Tuple{S,Ref{S}})
    x == closed || error("$x isn't equal to $closed")
    x, y, closed <: y
end

function main()
    qs = GEN == "tuples" ? by_driver(tpair) : GEN == "kinds" ? by_driver(kpair) :
         [(GEN == "meets" ? meet_query : GEN == "bounds" ? bound_query : GEN == "respell" ? respell_query : error("no generator $GEN"))() for _ in 1:COUNT]
    n = Dict(k => 0 for k in (:true_, :wrongyes, :wrongno, :model, :refused, :gaveup, :gaveupwrong, :modelyes, :modelno))
    ex = Dict{Symbol,Any}(); most = 0
    note(k, s) = (n[k] += 1; (!haskey(ex, k) || length(s) < length(ex[k])) && (ex[k] = s))
    for (x, y, right) in qs
        j = x <: y
        text = string(x, "  <:  ", y)
        n[:true_] += right
        j && !right && note(:wrongyes, text)
        !j && right && note(:wrongno, text)
        a = try verdict(x, y) catch err; err isa SubModel.Unsupported ? :refused : rethrow() end
        m = "proposed" in ARGS ? (a === :yes ? true : a === :no ? false : :refused) :    # only `verdict` looks twice at bounds
            try msub(x, y) catch err; err isa SubModel.Unsupported ? :refused : rethrow() end
        most = max(most, STEPS[])
        m === :refused ? note(:refused, text) : m == j || note(:model, text)
        m === true && !right && note(:modelyes, text)
        m === false && right && note(:modelno, text)
        if a === :gave_up
            note(:gaveup, text)
            j == right || (n[:gaveupwrong] += 1)
        end
    end
    println("RESULT ", join([GEN; ARGS[4:end]], "-"), " pairs ", length(qs), " right_yes ", n[:true_], " wrong_yes ", n[:wrongyes], " wrong_no ", n[:wrongno],
            " model_differs ", n[:model], " model_wrong_yes ", n[:modelyes], " model_wrong_no ", n[:modelno], " refused ", n[:refused], " gave_up ", n[:gaveup], " gave_up_where_wrong ", n[:gaveupwrong])
    println("  most steps ", most)
    for k in (:wrongyes, :wrongno, :model, :modelyes, :modelno, :refused, :gaveup)
        haskey(ex, k) && println("  ", k, ": ", ex[k])
    end
end
main()
