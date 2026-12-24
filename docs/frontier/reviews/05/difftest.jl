# Difftest of model.jl against Julia's `<:` (RFC 05, spike 1). Run with the reference Julia:
#   julia +1.14.0-rc1 --startup-file=no difftest.jl [universe] [ablate]
# universe: `sig` (the types report's 706 types, probes/types/probe/x.jl, seed 3); `deep[:seed]` (a second
# generator: deeper nesting, unions inside invariant parameters, lower bounds, a two-parameter type;
# seed 7 is the one the model was debugged against); `wide[:seed]` (a third, never used while writing the
# model: three variables, bounds that mention outer variables, union upper bounds, nested `where`s);
# `vararg[:seed]` (Vararg tails: unbounded, integer length, a `where`-bound length N also used as `Val{N}`)
# and `typ[:seed]` (Type{X}, Type{<:B}, kinds, AnyType, TypeEgal, values as parameters), both mixed with
# the older pieces and both added with the model's Vararg/Type{}/value extension (seeds 1-99 used while
# debugging it; seeds of 1000 and up held out).
using Random
isdefined(@__MODULE__, :SubModel) || include(joinpath(@__DIR__, "model.jl"))
using .SubModel

# The report's generator (probes/types/probe/v.jl), unchanged.
const base = [Int, String, Float64, Real, Integer, Number, Any, Union{Int,String}, Union{Int,Float64}, Union{}]
const bnds = [Any, Real, Integer, Union{Int,String}, Int]
function gen(vars, d)
    r = rand(1:(d > 0 ? 7 : 3))
    r == 1 && return rand(base[1:end-1])
    r <= 3 && return rand(vars)
    r == 4 && return Ref{gen(vars, d - 1)}
    r == 5 && return Union{gen(vars, d - 1), gen(vars, d - 1)}
    r == 6 && return Tuple{gen(vars, d - 1), gen(vars, d - 1)}
    return Ref
end
function sig()
    T = TypeVar(:T, rand(bnds)); S = TypeVar(:S, rand(bnds))
    UnionAll(T, UnionAll(S, Tuple{gen([T, S], 2), gen([T, S], 2)}))
end
function sig_universe()
    Random.seed!(3)
    U = Any[]
    while length(U) < 700
        t = try sig() catch; continue end
        push!(U, t)
    end
    append!(U, Any[Tuple{Any,Any}, Tuple{Int,Any}, Tuple{Int,Int}, Tuple{T,T} where T, Tuple{Number,Number},
                   Tuple{Union{Int,String},Any}])
    U
end

# A second generator: depth 3, a two-parameter invariant type, lower bounds, nested UnionAlls.
struct P2{A,B} end
const lbs = [Union{}, Union{}, Union{}, Int, Union{Int,String}]
function gen2(vars, d)
    r = rand(1:(d > 0 ? 9 : 3))
    r == 1 && return rand(base[1:end-1])
    r <= 3 && return rand(vars)
    r == 4 && return Ref{gen2(vars, d - 1)}
    r == 5 && return Union{gen2(vars, d - 1), gen2(vars, d - 1)}
    r == 6 && return Tuple{gen2(vars, d - 1), gen2(vars, d - 1)}
    r == 7 && return P2{gen2(vars, d - 1), gen2(vars, d - 1)}
    if r == 8   # a nested existential: Ref{<:X} or Ref{>:X}
        W = TypeVar(:W, rand([Union{}, gen2(vars, 0)]), rand([Any, gen2(vars, 0)]))
        return try UnionAll(W, Ref{W}) catch; Ref end
    end
    return rand([Ref, P2])
end
function sig2()
    T = TypeVar(:T, rand(lbs), rand(bnds)); S = TypeVar(:S, rand(lbs), rand(bnds))
    UnionAll(T, UnionAll(S, Tuple{gen2([T, S], 3), gen2([T, S], 2)}))
end
function deep_universe(seed = 7)
    Random.seed!(seed)
    U = Any[]
    while length(U) < 700
        t = try sig2() catch; continue end
        push!(U, t)
    end
    U
end

const ubs3 = [Any, Any, Real, Integer, Union{Int,String}, Union{Int,Float64,String}, Number]
function gen3(vars, d)
    r = rand(1:(d > 0 ? 10 : 3))
    r == 1 && return rand(base[1:end-1])
    r <= 3 && return rand(vars)
    r == 4 && return Ref{gen3(vars, d - 1)}
    r == 5 && return Union{gen3(vars, d - 1), gen3(vars, d - 1)}
    r == 6 && return Tuple{gen3(vars, d - 1), gen3(vars, d - 1)}
    r == 7 && return Tuple{gen3(vars, d - 1)}
    r == 8 && return P2{gen3(vars, d - 1), gen3(vars, d - 1)}
    if r == 9   # an inner existential whose bounds may mention outer vars, used once or twice
        W = TypeVar(:W, rand([Union{}, Union{}, rand(vars), gen3(vars, 0)]), rand([Any, rand(vars), gen3(vars, 0)]))
        body = rand(Bool) ? Ref{W} : P2{W, rand([W, gen3(vcat(vars, W), 0)])}
        return try UnionAll(W, body) catch; Ref end
    end
    return rand([Ref, P2])
end
function sig3()
    T = TypeVar(:T, rand(lbs), rand(ubs3))
    S = TypeVar(:S, rand([Union{}, Union{}, T]), rand([Any, T, rand(ubs3)]))
    Q = TypeVar(:Q, rand(lbs), rand(ubs3))
    vars = [T, S, Q]
    body = rand(Bool) ? Tuple{gen3(vars, 2), gen3(vars, 2)} : Tuple{gen3(vars, 2), gen3(vars, 1), gen3(vars, 1)}
    UnionAll(T, UnionAll(S, UnionAll(Q, body)))
end
function wide_universe(seed = 1)
    Random.seed!(seed)
    U = Any[]
    while length(U) < 700
        t = try sig3() catch; continue end
        push!(U, t)
    end
    U
end

# A fourth generator, `vararg[:seed]`: tuples with Vararg tails (unbounded, integer length, and a
# `where`-bound length N, used once, twice, or also as a value parameter `Val{N}`), Tuple{}, inner
# `NTuple{M,X} where M` and `Tuple{Vararg{W}} where W`, mixed with the second generator's pieces.
const base4 = [Int, String, Real, Integer, Any, Union{Int,String}, Union{}, Tuple{}]
function va_tail(vars, Ns, d)
    el = gen4(vars, Ns, d - 1)
    r = rand(1:5)
    r <= 2 && return Vararg{el}
    r == 3 && return Vararg{el, 2}
    return isempty(Ns) ? Vararg{el} : Vararg{el, rand(Ns)}
end
function gen4tuple(vars, Ns, d)
    ps = Any[gen4(vars, Ns, d - 1) for _ in 1:rand(0:2)]
    rand() < 0.6 && push!(ps, va_tail(vars, Ns, d))
    Tuple{ps...}
end
function gen4(vars, Ns, d)
    r = rand(1:(d > 0 ? 10 : 3))
    r == 1 && return rand(base4)
    r <= 3 && return rand(vars)
    r == 4 && return Ref{gen4(vars, Ns, d - 1)}
    r == 5 && return Union{gen4(vars, Ns, d - 1), gen4(vars, Ns, d - 1)}
    r == 6 && return gen4tuple(vars, Ns, d)
    r == 7 && return P2{gen4(vars, Ns, d - 1), gen4(vars, Ns, d - 1)}
    r == 8 && return isempty(Ns) ? Val{rand([1, 2])} : Val{rand(Ns)}
    if r == 9   # an inner NTuple{M,X} where M, or Tuple{Vararg{W}} where W<:B
        M = TypeVar(:M)
        W = TypeVar(:W, Union{}, rand([Any, Integer, Real, rand(vars)]))
        return rand(Bool) ? UnionAll(M, Tuple{Vararg{gen4(vars, Ns, d - 1), M}}) : UnionAll(W, Tuple{Vararg{W}})
    end
    return rand([Ref, Tuple, Tuple{Vararg{Int}}, P2])
end
function sig4()
    T = TypeVar(:T, rand(lbs), rand(bnds))
    S = TypeVar(:S, rand([Union{}, Union{}, T]), rand([Any, T, rand(bnds)]))
    N = TypeVar(:N)
    useN = rand() < 0.7
    vars, Ns = [T, S], useN ? [N] : TypeVar[]
    ps = Any[gen4(vars, Ns, 2) for _ in 1:rand(0:2)]
    rand() < 0.7 && push!(ps, va_tail(vars, Ns, 2))
    body = Tuple{ps...}
    useN || return UnionAll(T, UnionAll(S, body))
    rand(Bool) ? UnionAll(N, UnionAll(T, UnionAll(S, body))) : UnionAll(T, UnionAll(S, UnionAll(N, body)))
end
const EXTRA4 = Any[Tuple{}, Tuple{Vararg{Int}}, Tuple{Vararg{Integer}}, NTuple{N,Int} where N, Tuple{Int,Int},
    Tuple{Vararg{Union{}}}, Tuple{Vararg{T}} where T, Tuple{T,Vararg{T}} where T, Tuple{Vararg{Any}}, Tuple,
    Tuple{Int,Vararg{Int,N}} where N, Tuple{Val{N},Vararg{Int,N}} where N, Tuple{Int,Vararg{Int,2}},
    NTuple{N,T} where {N,T}, Tuple{NTuple{N,Int},NTuple{N,String}} where N, Ref{NTuple{N,Int}} where N,
    Ref{Tuple{Vararg{Int}}}, Tuple{Vararg{Union{Int,String}}}, Tuple{Int,Vararg{Union{Int,String}}}]
function vararg_universe(seed = 1)
    Random.seed!(seed)
    U = copy(EXTRA4)
    while length(U) < 700
        t = try sig4() catch; continue end
        push!(U, t)
    end
    U
end

# A fifth generator, `typ[:seed]`: Type{X} (X closed, a variable, a union, a UnionAll, Union{}),
# Type{<:B}, Union{T,Type{T}}, the kinds, AnyType, TypeEgal, and values as parameters (Val{1},
# Val{:a}, Val{T}), mixed with unions, bounded variables, invariant Ref/P2, nested wheres and a few
# Vararg tails.
const kinds5 = [DataType, UnionAll, Union, Core.TypeofBottom, Type, Core.AnyType]
const bnds5 = [Any, Any, Real, Integer, Union{Int,String}, Int, DataType, Type, Union{DataType,UnionAll}]
const lbs5 = [Union{}, Union{}, Union{}, Int, Type{Int}, Union{Int,String}]
function typearg(vars, d)
    r = rand(1:8)
    r == 1 && return rand([Int, Integer, Union{Int,String}, Ref, Union{}, Vector, Tuple{Int}, Any, Nothing])
    r <= 3 && return rand(vars)
    r == 4 && return Union{rand(vars), rand([Nothing, Int])}
    r == 5 && return Ref{rand(vars)}
    r == 6 && return gen5(vars, d - 1)
    r == 7 && return Tuple{rand(vars)}
    return Union{Nothing, rand([Vector, Ref, Int])}
end
function gen5(vars, d)
    r = rand(1:(d > 0 ? 14 : 4))
    r == 1 && return rand(base[1:end-1])
    r <= 3 && return rand(vars)
    r == 4 && return rand(kinds5)
    r == 5 && return Type{typearg(vars, d)}
    if r == 6   # Type{<:B}
        W = TypeVar(:W, Union{}, rand([Integer, Any, Real, Ref, rand(vars)]))
        return UnionAll(W, Type{W})
    end
    r == 7 && return Val{rand([1, 2, :a, rand(vars)])}
    r == 8 && return Ref{gen5(vars, d - 1)}
    r == 9 && return Union{gen5(vars, d - 1), gen5(vars, d - 1)}
    r == 10 && return Tuple{gen5(vars, d - 1), gen5(vars, d - 1)}
    r == 11 && return P2{gen5(vars, d - 1), gen5(vars, d - 1)}
    r == 12 && return (v = rand(vars); Union{v, Type{v}})
    r == 13 && return rand(Bool) ? Tuple{Vararg{gen5(vars, d - 1)}} : Tuple{gen5(vars, d - 1), Vararg{gen5(vars, d - 1)}}
    return rand([Ref, Val, Type, Core.TypeEgal{Int}, Core.TypeEgal{Vector}])
end
function sig5()
    T = TypeVar(:T, rand(lbs5), rand(bnds5))
    S = TypeVar(:S, rand([Union{}, Union{}, T]), rand([Any, T, rand(bnds5)]))
    vars = [T, S]
    r = rand()
    body = r < 0.65 ? Tuple{gen5(vars, 2), gen5(vars, 2)} : r < 0.85 ? Tuple{gen5(vars, 2), Vararg{gen5(vars, 1)}} :
        Tuple{gen5(vars, 2), gen5(vars, 1), gen5(vars, 1)}
    UnionAll(T, UnionAll(S, body))
end
const EXTRA5 = Any[Type{Int}, Type{<:Integer}, Type{T} where T, Type{Union{Int,String}}, Type{Ref}, Type{Union{}},
    DataType, UnionAll, Union, Type, Core.TypeofBottom, Core.AnyType, Val{1}, Val{2}, Val{:a}, Val{N} where N,
    Array{Int,1}, Array{T,1} where T, Type{Vector}, Union{DataType,UnionAll}, Tuple{Type{T},T} where T,
    Tuple{Type{Union{Nothing,Vector}},Nothing}, Tuple{Type{Union{T,Nothing}},T} where T, Core.TypeEgal{Int},
    Tuple{Type{Int},Type{Int}}, Tuple{T,T} where T, Type{Type{T}} where T]
function typ_universe(seed = 1)
    Random.seed!(seed)
    U = copy(EXTRA5)
    while length(U) < 700
        t = try sig5() catch; continue end
        push!(U, t)
    end
    U
end

julia_sub(a, b) = try a <: b catch e; e isa StackOverflowError ? :overflow : :error end
model_sub(a, b) = try msub(a, b) catch e; e isa SubModel.Unsupported ? Symbol("unsupported:", e.what) : Symbol("crash:", typeof(e)) end

function compare(U; quiet = false)
    N = length(U)
    J = [julia_sub(U[i], U[j]) for i in 1:N, j in 1:N]
    t0 = time()
    M = [model_sub(U[i], U[j]) for i in 1:N, j in 1:N]
    dt = time() - t0
    bad = Tuple{Int,Int}[]
    other = Dict{Any,Int}()
    for i in 1:N, j in 1:N
        if M[i, j] isa Bool && J[i, j] isa Bool
            M[i, j] == J[i, j] || push!(bad, (i, j))
        else
            k = (M[i, j] isa Bool ? :julia : M[i, j], J[i, j] isa Bool ? :ok : J[i, j])
            other[k] = get(other, k, 0) + 1
        end
    end
    if !quiet
        println("pairs ", N * N, ", disagreements ", length(bad), " (", round(100 * length(bad) / (N * N), digits = 4),
                "%), agreement ", round(100 * (1 - length(bad) / (N * N)), digits = 4), "%, model time ",
                round(dt, digits = 1), " s")
        println("  not compared: ", other)
        mt = count(((i, j),) -> M[i, j] === true, bad)
        println("  model true, Julia false: ", mt, "; model false, Julia true: ", length(bad) - mt)
        sort!(bad, by = ((i, j),) -> length(string(U[i])) + length(string(U[j])))
        for (i, j) in first(bad, 12)
            println("    ", U[i], "  <:  ", U[j], "   julia=", J[i, j], " model=", M[i, j])
        end
    end
    J, M, bad
end

# Hand cases: the RFC's evidence table and the report's probes.
struct S{T<:Integer} end
const HAND = Any[
    (S{T} where T, S), (Tuple{T} where String<:T<:Int, Union{}),
    (Tuple{T,S} where {T<:Int,S<:Int}, Tuple{Int,Int}), (Tuple{Int,Int}, Tuple{T,T} where T),
    (Tuple{T,S} where {T<:Int,S<:Int}, Tuple{T,T} where T),
    (Tuple{Number,Number}, Tuple{T,T} where T>:Number), (Tuple{Number,Number}, Tuple{T,T} where T),
    (Tuple{Int,String}, Tuple{T,T} where T), (Tuple{Int,String}, Tuple{T,T} where T>:Union{Int,String}),
    (Tuple{Number,Number,Ref{Number}}, Tuple{T,T,Ref{T}} where T),
    (Tuple{T,T,Ref{T}} where T, Tuple{S,S,Ref{Q}} where Q where S),
    (Ref{Pair{T,T} where T}, Ref), (Ref{Union{Tuple{Int},Tuple{String}}}, Ref{Tuple{Union{Int,String}}}),
    (Tuple{Ref{Ref},Ref{Int}}, Tuple{S,Ref{S}} where S), (Vector{Int}, AbstractVector{<:Integer}),
    (Vector{Vector{Int}}, Vector{<:Vector}), (Ref{Ref{Int}}, Ref{<:Ref}), (Ref{Ref}, Ref{<:Ref}),
    (Tuple{Ref{Int},Int}, Tuple{Ref{T},T} where T), (Tuple{Ref{Integer},Int}, Tuple{Ref{T},T} where T),
    (Tuple{Union{Int,String},Int}, Tuple{T,T} where T), (Tuple{Int,Union{Int,String}}, Tuple{T,T} where T),
    # Vararg
    (Tuple{Vararg{Int}}, Tuple{Vararg{Integer}}), (Tuple{Int,Int}, NTuple{N,Int} where N),
    (Tuple{}, Tuple{Vararg{T}} where T), (Tuple{Vararg{Union{}}}, Tuple{}), (Tuple{}, Tuple{Vararg{Union{}}}),
    (Tuple{Vararg{Int}}, NTuple{N,Int} where N), (NTuple{N,Int} where N, Tuple{Int,Vararg{Int}}),
    (Tuple{Int,String}, Tuple{Vararg{T}} where T), (Tuple{Int,Int,Vararg{Int,N}} where N, NTuple{M,Int} where M),
    (Ref{NTuple{2,Int}}, Ref{NTuple{N,Int}} where N), (Tuple{Val{2},Int,Int}, Tuple{Val{N},Vararg{Int,N}} where N),
    (Val{Tuple{Any,Any}}, Val{Tuple{T,T,Vararg{T,N}} where T} where N),
    # Type{}, kinds, values
    (Type{Int}, Type{<:Integer}), (Type{Int}, DataType), (Core.TypeofBottom, Type{T} where T), (Type{Vector}, UnionAll),
    (Type{Int}, Union{DataType,UnionAll}), (Type{Union{}}, Core.TypeofBottom), (Core.TypeofBottom, Type{Union{}}),
    (DataType, Type), (Type, DataType), (Type{Union{Int,String}}, Union), (Tuple{Type{Int},Type{Int}}, Tuple{T,T} where T),
    (Tuple{Type{Union{Nothing,Vector}},Nothing}, Tuple{Type{Union{T,Nothing}},T} where T),
    (Tuple{Core.TypeEgal{Vector},Core.TypeEgal{Array},Type{Matrix}}, Tuple{Vararg{T}} where T),
    (Tuple{Tuple{Core.TypeEgal{Int}},Tuple{DataType}}, Tuple{Vararg{T}} where T),
    (Val{1}, Val{N} where N), (Val{1}, Val{2}), (Val{:a}, Val{T} where T<:Integer), (Array{Int,1}, Array{T,N} where {T,N}),
]
function hand()
    nb = 0
    for (a, b) in HAND
        j, m = julia_sub(a, b), model_sub(a, b)
        j == m || (nb += 1; println("  hand disagreement: ", a, " <: ", b, " julia=", j, " model=", m))
    end
    println("hand cases ", length(HAND), ", disagreements ", nb)
end

function main()
    which = get(ARGS, 1, "sig")
    name, seed = occursin(':', which) ? (split(which, ':')[1], parse(Int, split(which, ':')[2])) : (which, nothing)
    U = name == "deep" ? deep_universe(something(seed, 7)) : name == "wide" ? wide_universe(something(seed, 1)) :
        name == "vararg" ? vararg_universe(something(seed, 1)) : name == "typ" ? typ_universe(something(seed, 1)) :
        name == "sig" ? sig_universe() : error("unknown universe $name: sig, deep:<seed>, wide:<seed>, vararg:<seed>, typ:<seed>")
    println(VERSION, ", universe ", which, ", ", length(U), " types, ",
            count(t -> !Base.has_free_typevars(t) && !(t isa UnionAll), U), " without variables")
    hand()
    J, M, bad = compare(U)
    if get(ARGS, 2, "") == "ablate"
        for f in sort(collect(keys(FEATURES)))
            FEATURES[f] = false
            _, M2, bad2 = compare(U; quiet = true)
            FEATURES[f] = true
            extra = setdiff(bad2, bad)
            fixed = setdiff(bad, bad2)
            ex = isempty(extra) ? "" : (k = argmin(((i, j),) -> length(string(U[i], U[j])), extra); string(U[k[1]], "  <:  ", U[k[2]], "  julia=", J[k...]))
            println("  without ", rpad(f, 13), ": +", length(extra), " disagreements, -", length(fixed), "   ", ex)
        end
    end
end
if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
