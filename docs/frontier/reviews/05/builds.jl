# Compare another Julia build with rc1 and with the spec that RFC 05 proposes, on every pair of the random universes.
#
#   julia            -O1 --startup-file=no builds.jl answers rc1.bin   sig deep:7 typ:1     this Julia's answers
#   julia            -O1 --startup-file=no builds.jl spec    spec.bin  sig deep:7 typ:1     the spec's (run it on rc1)
#   path/to/julia    -O1 --startup-file=no builds.jl answers other.bin sig deep:7 typ:1
#   julia            -O1 --startup-file=no builds.jl compare rc1.bin other.bin spec.bin     (on rc1)
#   julia            -O1 --startup-file=no builds.jl explain rc1.bin spec.bin               (on rc1)
#
# Types that print differently in the two builds are left out. `compare` counts three pairings: other against rc1, spec
# against rc1, spec against other. "left empty": the spec says no, the build says yes, and no choice from a small pool
# meets the declared bounds of the left side's variables. That side has no values, so the yes is right. `explain` gives the reason for each give-up, and asks oracle.jl about each
# yes of rc1 that the spec turns into a no.
include(joinpath(@__DIR__, "envtest.jl"))
using Serialization

@nospecialize
function spec_answer(x, y)      # with PROPOSED switched off
    r = try verdict(x, y; budget = 1_000_000) catch err; err isa Unsupported ? :refused : rethrow() end
    r === :yes ? 0x01 : r === :no ? 0x00 : 0x02
end
function answers(answer, out, us)
    all = Dict{String,Any}()
    for u in us
        U = universe(u); n = length(U); bits = fill(0x00, n^2)
        for i in 1:n, j in 1:n
            bits[(i-1)*n+j] = answer(U[i], U[j])
        end
        all[u] = (n, bits, [string(t) for t in U])
        println("RESULT ", u, " pairs ", n^2, " yes ", count(==(0x01), bits), " gave_up ", count(==(0x02), bits))
    end
    serialize(out, all)
end

spec_le(x, y) = spec_answer(x, y) == 0x01
put_in(t, v, w) = t === v ? w : (u = t isa Type ? UnionAll(v, t) : t; u isa UnionAll && u.var === v ? u{w} : t)
function closed_parts!(out, t)  # the closed types inside `t`
    t isa Type && !Base.has_free_typevars(t) && push!(out, t)
    t isa Union ? (closed_parts!(out, t.a); closed_parts!(out, t.b)) : t isa UnionAll ? closed_parts!(out, t.body) :
        t isa DataType && foreach(p -> closed_parts!(out, p), t.parameters)
    out
end
function empty_left(x)
    vs = TypeVar[]
    while x isa UnionAll; push!(vs, x.var); x = x.body; end
    pool = Any[Union{}, Any, Int, String, Union{Int,String}, Real, Integer, Ref, DataType]
    foreach(v -> (closed_parts!(pool, v.lb); closed_parts!(pool, v.ub)), vs)
    unique!(pool)
    function go(i, bounds)      # `bounds`: those of the variables from `i` on, with the earlier ones put in
        i > length(vs) && return true
        lb, ub = bounds[1]
        any(w -> spec_le(lb, w) && spec_le(w, ub) &&
                 go(i + 1, Any[(put_in(l, vs[i], w), put_in(u, vs[i], w)) for (l, u) in bounds[2:end]]), pool)
    end
    !go(1, Any[(v.lb, v.ub) for v in vs])
end

function compare(files)
    rc1, other, spec = deserialize.(files)
    pairs = skipped = gave_up = 0
    c = Dict{Any,Int}(); ex = Dict{Any,String}()
    for u in sort!(collect(keys(rc1)))
        haskey(other, u) && haskey(spec, u) || continue
        n, a, sa = rc1[u]; _, b, sb = other[u]; s = spec[u][2]
        U = universe(u); same = sa .== sb; empty = Dict{Int,Bool}()
        for i in 1:n, j in 1:n
            same[i] && same[j] || (skipped += 1; continue)
            pairs += 1; k = (i-1)*n+j
            s[k] == 0x02 && (gave_up += 1)
            for (name, p, q) in (("other against rc1", a[k], b[k]), ("spec against rc1", a[k], s[k]), ("spec against other", b[k], s[k]))
                p == q && continue
                to = q == 0x02 ? "gave up" : q == 0x01 ? "no to yes" :
                    startswith(name, "spec") && get!(() -> empty_left(U[i]), empty, i) ? "yes to no, left empty" : "yes to no"
                key = (name, to); c[key] = get(c, key, 0) + 1
                t = "$(U[i])  <:  $(U[j])"; (!haskey(ex, key) || length(t) < length(ex[key])) && (ex[key] = t)
            end
        end
    end
    println("RESULT pairs ", pairs, " skipped ", skipped, " spec_gave_up ", gave_up)
    for k in sort!(collect(keys(c))); println("  ", k[1], ", ", k[2], ": ", c[k], "   for example ", first(ex[k], 300)); end
end

function explain(files)
    rc1, spec = deserialize.(files); c = Dict{String,Int}(); ex = Dict{String,String}()
    unfixed(f) = (foreach(k -> FEATURES[k] = true, PROPOSED); try f() finally foreach(k -> FEATURES[k] = false, PROPOSED) end)
    for u in sort!(collect(keys(spec)))
        n, a, _ = rc1[u]; s = spec[u][2]; U = universe(u); empty = Dict{Int,Bool}()
        for i in 1:n, j in 1:n
            k = (i-1)*n+j
            key = if s[k] == 0x02
                why = try string(verdict(U[i], U[j]; budget = 1_000_000)) catch err; err isa Unsupported ? err.what : rethrow() end
                string("gave up, ", why, ", rc1 says ", a[k] == 0x01 ? "yes" : "no")
            elseif a[k] == 0x01 && s[k] == 0x00
                string("yes to no, the oracle says ", unfixed(() -> Base.invokelatest(judge, U[i], U[j], true)), get!(() -> empty_left(U[i]), empty, i) ? ", left empty" : "")
            else continue end
            c[key] = get(c, key, 0) + 1
            t = "$(U[i])  <:  $(U[j])"; (!haskey(ex, key) || length(t) < length(ex[key])) && (ex[key] = t)
        end
    end
    println("RESULT explain ", sum(values(c); init = 0))
    for k in sort!(collect(keys(c))); println("  ", k, ": ", c[k], "   for example ", first(ex[k], 300)); end
end

if ARGS[1] == "explain"
    include(joinpath(@__DIR__, "oracle.jl"))
    foreach(k -> FEATURES[k] = false, PROPOSED)
    explain(ARGS[2:3])
elseif ARGS[1] == "compare"
    foreach(k -> FEATURES[k] = false, PROPOSED)
    compare(ARGS[2:4])
elseif ARGS[1] == "spec"
    foreach(k -> FEATURES[k] = false, PROPOSED)
    answers(spec_answer, ARGS[2], ARGS[3:end])
else
    answers((x, y) -> x <: y ? 0x01 : 0x00, ARGS[2], ARGS[3:end])
end
