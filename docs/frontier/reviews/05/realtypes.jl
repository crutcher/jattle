# RFC 05, item 3: the model, the fast path and the ADR candidates on types from real code.
#   julia +1.14.0-rc1 --startup-file=no realtypes.jl <corpus> [shard/nshards]
# Corpora, all from a fresh session with every standard library loaded:
#   sigs    for each function name, every ordered pair of its methods' signatures
#   unions  each signature against unions of 2, 5 and 12 of its siblings, both ways
#   calls   each compiled specialization's argument types against its own method and up to 24 others of
#           the same name, and its static parameters against the model's environment
#   casts   the parameter types of the signatures, one element at a time: `a <: b` over the distinct ones,
#           a random 1 in 500 of the ordered pairs
# Run with another build of Julia, the model still stands for rc1: `bad` then counts the answers that
# build changed. One line of counts per shard; `bad`, `envbad`, `spbad` and the switches print examples.
include(joinpath(@__DIR__, "measure.jl"))
using Random
for lib in readdir(Sys.STDLIB)      # as many real signatures as a fresh session can have
    isfile(joinpath(Sys.STDLIB, lib, "src", "$lib.jl")) || continue
    try Core.eval(Main, :(import $(Symbol(lib)))) catch; end
end

function methods_by_name()
    byname = Dict{Symbol,Vector{Method}}()
    Base.visit(Core.methodtable) do m
        m isa Method && push!(get!(byname, m.name, Method[]), m)
    end
    # an order that hardly depends on the build: the file and line
    names = sort!(collect(keys(byname)); by = string)
    for n in names
        ms = byname[n]
        byname[n] = ms[sortperm([(string(m.file), m.line) for m in ms])]
    end
    names, byname
end

# The compiled code's own record: what dispatch bound each static parameter to.
function check_sparams!(c, mi, m)
    m.sig isa UnionAll && mi.specTypes <: m.sig || return
    want = Any[mi.sparam_vals...]
    length(want) == SubModel.env_size(m.sig) || return
    got = dispatch_env(mi.specTypes, m.sig)[2]
    hit!(c, :spchecked)
    if !same_env(want, got)
        hit!(c, :spbad)
        example!(c, :spbad, "$(short(mi.specTypes))  in  $(short(m.sig))\n      julia=$(showenv(want))\n      model=$(showenv(got))")
    end
    nothing
end

instances(m) = (s = m.specializations; s isa Core.MethodInstance ? Any[s] : Any[x for x in s if x isa Core.MethodInstance])

function run_corpus(which, k, n)
    names, byname = methods_by_name()
    c = Count()
    turn = 0
    mine() = (turn += 1; mod1(turn, n) == k)
    if which == "sigs"
        for f in names, a in byname[f]
            mine() || continue
            for b in byname[f]
                a === b || check!(c, a.sig, b.sig)
            end
        end
    elseif which == "unions"
        for f in names
            v = byname[f]
            for (i, a) in enumerate(v), w in (2, 5, 12)
                length(v) > w || continue
                mine() || continue
                u = Union{Any[v[mod1(i + j, length(v))].sig for j in 1:w]...}
                check!(c, a.sig, u)
                check!(c, u, a.sig)
            end
        end
    elseif which == "calls"
        for f in names, m in byname[f], mi in instances(m)
            mine() || continue
            rng = Xoshiro(hash(string(mi.specTypes)))
            others = byname[f]
            check!(c, mi.specTypes, m.sig)
            check_sparams!(c, mi, m)
            for o in (length(others) <= 25 ? others : rand(rng, others, 24))
                o === m || check!(c, mi.specTypes, o.sig)
            end
        end
    elseif which == "casts"
        seen = Set{Any}()
        ts = Any[]
        for f in names, m in byname[f]
            for p in Base.unwrap_unionall(m.sig).parameters
                t = Base.isvarargtype(p) ? Base.unwrapva(p) : p
                t isa TypeVar && (t = t.ub)
                t isa Type || continue
                t = Base.rewrap_unionall(t, m.sig)
                Base.has_free_typevars(t) && continue
                t in seen || (push!(seen, t); push!(ts, t))
            end
        end
        ts = ts[sortperm(map(string, ts))]
        rng = Xoshiro(5)
        for a in ts, b in ts
            rand(rng, 1:500) == 1 || continue
            mine() && check!(c, a, b)
        end
    else
        error("unknown corpus $which")
    end
    report(which, c)
end

if abspath(PROGRAM_FILE) == @__FILE__
    k, n = length(ARGS) > 1 ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    run_corpus(ARGS[1], k, n)
end
