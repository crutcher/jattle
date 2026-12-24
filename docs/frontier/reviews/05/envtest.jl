# Compares model.jl's environments with rc1's (RFC 05, item 4): for each ordered pair of a universe, the
# answer against `<:`, and for each `true` the static parameters against what `jl_subtype_env` returns.
#   julia +1.14.0-rc1 --startup-file=no envtest.jl <universe> [shard/nshards] [ablate]
# Universes as in difftest.jl. Two environments are equal when their slots are, up to the identity of the
# type variables that the search made (their names and bounds must agree).
include(joinpath(@__DIR__, "difftest.jl"))

function julia_env(x, y)
    n = SubModel.env_size(y)
    env = Vector{Any}(undef, n)
    ok = ccall(:jl_subtype_env, Cint, (Any, Any, Ptr{Any}, Cint), x, y, env, n) != 0
    ok, Any[isassigned(env, i) ? env[i] : UNSET for i in 1:n]
end

function alpha(a, b, m)
    a === b && return true
    typeof(a) === typeof(b) || return false
    if a isa TypeVar
        haskey(m, a) && return m[a] === b
        m[a] = b
        return a.name === b.name && alpha(a.lb, b.lb, m) && alpha(a.ub, b.ub, m)
    elseif a isa Core.SimpleVector
        return length(a) == length(b) && all(alpha(p, q, m) for (p, q) in zip(a, b))
    elseif a isa UnionAll
        return alpha(a.var, b.var, m) && alpha(a.body, b.body, m)
    elseif a isa Union
        return alpha(a.a, b.a, m) && alpha(a.b, b.b, m)
    elseif a isa DataType
        return a.name === b.name && length(a.parameters) == length(b.parameters) &&
               all(alpha(p, q, m) for (p, q) in zip(a.parameters, b.parameters))
    elseif a isa Core.TypeofVararg
        return isdefined(a, :T) == isdefined(b, :T) && isdefined(a, :N) == isdefined(b, :N) &&
               (!isdefined(a, :T) || alpha(a.T, b.T, m)) && (!isdefined(a, :N) || alpha(a.N, b.N, m))
    elseif a isa Core.TypeEq || a isa Core.TypeEgal
        return alpha(getfield(a, :T), getfield(b, :T), m)
    end
    false
end
same_env(a, b) = length(a) == length(b) && (m = IdDict(); all(alpha(p, q, m) for (p, q) in zip(a, b)))
showslot(s) = s === UNSET ? "NULL" : s isa Core.SimpleVector && length(s) == 2 ?
    string("?(", s[1], s[1] isa TypeVar ? string(" in ", s[1].lb, "..", s[1].ub) : "", s[2] ? ", constrained)" : ")") : repr(s)
showenv(e) = string("[", join(map(showslot, e), ", "), "]")

mutable struct Tally
    pairs::Int; bad::Int; true_::Int; envs::Int; envbad::Int; slots::Int; undefined::Int; skipped::Int; valuebad::Int
    examples::Vector{String}
end
Tally() = Tally(0, 0, 0, 0, 0, 0, 0, 0, 0, String[])
# Do two slots give a method the same parameter: the same value, or none?
same_value(p, q) = (a = defined_value(p); b = defined_value(q); a === nothing ? b === nothing : b !== nothing && something(a) === something(b))
function envcheck!(t::Tally, x, y; limit = 6)
    t.pairs += 1
    j = julia_sub(x, y)
    m = model_sub(x, y)
    if !(j isa Bool && m isa Bool)
        t.skipped += 1
        return
    end
    j == m || (t.bad += 1; length(t.examples) < limit && push!(t.examples, "ANSWER $x  <:  $y  julia=$j model=$m"))
    j || return
    t.true_ += 1
    y isa UnionAll || return
    je = julia_env(x, y)[2]
    me = try msub_env(x, y)[2] catch err; Any[err] end
    t.envs += 1
    t.slots += length(je)
    t.undefined += count(s -> defined_value(s) === nothing, je)
    if !same_env(je, me)
        t.envbad += 1
        all(((p, q),) -> same_value(p, q), zip(je, me)) || (t.valuebad += 1)
        length(t.examples) < limit && push!(t.examples, "ENV $x  <:  $y\n      julia=$(showenv(je))\n      model=$(showenv(me))")
    end
    nothing
end
function universe(which)
    name, seed = occursin(':', which) ? (split(which, ':')[1], parse(Int, split(which, ':')[2])) : (which, nothing)
    name == "sig" && return sig_universe()
    f = getfield(@__MODULE__, Symbol(name, "_universe"))
    seed === nothing ? f() : f(seed)
end
line(t) = string("pairs ", t.pairs, " bad ", t.bad, " true ", t.true_, " envs ", t.envs, " envbad ", t.envbad, " slots ", t.slots,
                 " undefined ", t.undefined, " skipped ", t.skipped, " valuebad ", t.valuebad)
if abspath(PROGRAM_FILE) == @__FILE__
    which = ARGS[1]
    k, n = length(ARGS) > 1 && occursin('/', ARGS[2]) ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    U = universe(which)
    rows = k:n:length(U)
    if "ablate" in ARGS
        pairs = [(U[i], U[j]) for i in rows for j in eachindex(U) if julia_sub(U[i], U[j]) === true && U[j] isa UnionAll]
        want = [julia_env(x, y)[2] for (x, y) in pairs]
        for f in [:none; :lb_required; :inner_subst; :channel; :pins; :tainted; :widen_env; :spell_keep; :pointers; :meet_opaque]
            f === :none || (FEATURES[f] = false)
            nb = count(((p, w),) -> (r = try msub_env(p...) catch; (false, Any[]) end; !(r[1] && same_env(w, r[2]))), zip(pairs, want))
            f === :none || (FEATURES[f] = true)
            println("ABLATE ", which, " ", f, " ", nb, " of ", length(pairs))
        end
    else
        t = Tally()
        for i in rows, j in eachindex(U)
            envcheck!(t, U[i], U[j])
        end
        println("RESULT ", which, " ", line(t))
        foreach(s -> println("  ", s), t.examples)
    end
end
