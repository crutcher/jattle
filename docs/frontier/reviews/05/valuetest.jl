# Test the spec that RFC 05 proposes against values. The types have two shapes that random universes seldom make:
#   repeats    tuples, often of any length, whose elements are unions or abstract, against such tuples with variables
#   unions     a tuple of unions against a union of tuples, of which some have a variable
#
#   julia -O1 --startup-file=no valuetest.jl repeats|unions SEED PAIRS [rc1]
#
# A yes is wrong if the left side has a value that the right side lacks. The type of a value is concrete, and asking whether
# it is below the right side is the simplest query there is: what a call asks. The spec answers those, since rc1 gets some of
# them wrong (540, 926). `rc1` tests this Julia's `<:` in the same way.
#   wrong_yes  a yes, and a value (of up to TRIES drawn) that isn't in the right side
#   gained     the spec says yes, no value drawn is outside, and rc1 says no: a wrong no of rc1
#   lost       rc1 says yes, the spec says no, and every value drawn is in the right side: a right yes lost, or bad luck
# The first version came from the review of 2026-12-24. It found that two copies of a repeated element aren't enough.
include(joinpath(@__DIR__, "model.jl")); using .SubModel
Base.Experimental.@compiler_options infer=false
using Random
const M = SubModel
const SHAPE = ARGS[1]
const SEED, PAIRS = parse.(Int, ARGS[2:3])
const TEST_RC1 = length(ARGS) > 3
const RNG = Xoshiro(SEED)
const TRIES = 60
const PLAIN = Any[Int, String, Float64, Char]
r(n) = rand(RNG, n)
some_union() = Union{shuffle(RNG, PLAIN)[1:r(1:4)]...}

function left_element(d)        # closed, nested up to `d` deep
    k = r(1:11)
    d == 0 || k <= 4 ? some_union() :
    k <= 6 ? Tuple{[left_element(d - 1) for _ in 1:r(1:2)]...} :
    k == 7 ? Ref{r(PLAIN)} :
    k == 8 ? Union{(Ref{t} for t in shuffle(RNG, PLAIN)[1:r(2:3)])...} :
    k == 9 ? Tuple{Vararg{left_element(d - 1)}} :
    k == 10 ? Tuple{left_element(d - 1), Vararg{left_element(d - 1)}} : r((Integer, Real, Signed))
end
function left()
    k = r(1:4)
    k == 1 ? Tuple{[left_element(2) for _ in 1:r(1:3)]...} : k == 2 ? Tuple{Vararg{left_element(2)}} :
    k == 3 ? Tuple{left_element(1), Vararg{left_element(2)}} : Tuple{left_element(1), left_element(1), Vararg{left_element(1)}}
end
function right_element(d, vs)
    k = r(1:12)
    d == 0 || k <= 3 ? r(vs) : k <= 5 ? Union{r(vs), r(vs)} : k == 6 ? Union{r(vs), r(PLAIN)} :
    k <= 8 ? Tuple{[right_element(d - 1, vs) for _ in 1:r(1:2)]...} : k == 9 ? Ref{r(vs)} : k == 10 ? Union{Ref{r(vs)}, Ref{r(vs)}} :
    k == 11 ? Tuple{Vararg{right_element(d - 1, vs)}} : Any
end
function right()
    vs = TypeVar[]
    for i in 1:r(1:3)
        k = r(1:10)
        lb = k == 1 && !isempty(vs) ? r(vs) : k == 2 ? r(PLAIN) : Union{}
        ub = lb !== Union{} ? r((Any, Any, Union{PLAIN...})) : k <= 4 && !isempty(vs) ? r(vs) :
            r((Any, Any, Any, Union{Int,String}, Real, Number, Tuple))
        push!(vs, TypeVar(Symbol(:T, i), lb, ub))
    end
    k = r(1:4)
    t = k == 1 ? Tuple{[right_element(2, vs) for _ in 1:r(1:3)]...} : k == 2 ? Tuple{Vararg{right_element(2, vs)}} :
        k == 3 ? Tuple{right_element(1, vs), Vararg{right_element(2, vs)}} :
        Tuple{right_element(1, vs), right_element(1, vs), Vararg{right_element(1, vs)}}
    foldl((b, v) -> UnionAll(v, b), reverse(vs); init = t)
end
some_union(k) = Union{shuffle(RNG, PLAIN)[1:k]...}
function unions_pair()
    n = r(2:3)
    x = Tuple{[(k = r(1:8); k <= 5 ? some_union(2) : k == 6 ? some_union(3) : k == 7 ? some_union(1) : Union{Ref{Int},r(PLAIN)}) for _ in 1:n]...}
    alternatives = map(1:r(2:3)) do _
        v = TypeVar(:T, Union{}, r((Any, Any, Real, Union{Int,String})))
        t = Tuple{[(k = r(1:9); k <= 2 ? v : k <= 4 ? some_union(1) : k <= 6 ? some_union(2) : k == 7 ? some_union(3) :
                    k == 8 ? Union{v,r(PLAIN)} : Ref{v}) for _ in 1:n]...}
        UnionAll(v, t)
    end
    x, Union{alternatives...}
end
const KINDS = Dict{Any,Any}(Integer => [Int, Int8, Int16, Bool], Real => [Int, Int8, Float64, Bool], Signed => [Int, Int8, Int16])
function value_type(t)          # the type of a random value of `t`
    haskey(KINDS, t) && return r(KINDS[t])
    t isa Union && return value_type(r(Bool) ? t.a : t.b)
    if M.is_tuple_type(t)
        es = Any[]
        for p in t.parameters
            M.is_vararg(p) ? (for _ in 1:r(0:5); push!(es, value_type(M.va_T(p))); end) : push!(es, value_type(p))
        end
        return Tuple{es...}
    end
    t isa DataType && t.name === Base.typename(Ref) || return t
    p = t.parameters[1]
    r((Base.RefValue{p}, Base.RefArray{p,Vector{p},Nothing}, Base.RefArray{p,Matrix{p},Nothing}))
end
function spec(x, y)
    foreach(k -> FEATURES[k] = false, PROPOSED)
    a = try verdict(x, y; budget = 200_000) catch err; err isa Unsupported ? :gave_up : rethrow() end
    foreach(k -> FEATURES[k] = true, PROPOSED)
    a
end
outside(x, y) = (for _ in 1:TRIES; v = value_type(x); spec(v, y) === :no && return v; end; nothing)

function main()
    c = Dict(k => 0 for k in (:yes, :no, :gave_up, :wrong_yes, :lost, :rc1_yes, :gained)); ex = Dict{Symbol,String}()
    note(k, s) = (c[k] += 1; (!haskey(ex, k) || length(s) < length(ex[k])) && (ex[k] = s))
    for _ in 1:PAIRS
        x, y = SHAPE == "unions" ? unions_pair() : (left(), right())
        j = x <: y; a = TEST_RC1 ? (j ? :yes : :no) : spec(x, y)
        c[a] += 1; c[:rc1_yes] += j
        if a === :yes
            v = outside(x, y)
            v === nothing || note(:wrong_yes, "$x  <:  $y   value of type $v")
            v === nothing && !j && note(:gained, "$x  <:  $y")
        elseif a === :no && j
            outside(x, y) === nothing && note(:lost, "$x  <:  $y")
        end
    end
    println("RESULT ", SHAPE, " seed ", SEED, " pairs ", PAIRS, " ", join(("$k $(c[k])" for k in (:yes, :no, :gave_up, :rc1_yes, :wrong_yes, :lost, :gained)), " "))
    for (k, s) in ex; println("  ", k, ": ", first(s, 400)); end
end
main()
