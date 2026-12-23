# Does rc1's release-build fast path (`jl_obvious_subtype`) change any `<:` answer? (RFC 05 review)
# In release builds `jl_subtype_env` returns the fast path's answer without searching when it is `false`,
# and when it is `true` and no environment is asked for (subtype.c:4129). Asking for an environment
# runs the full search after a `true` from the fast path, so for those pairs Julia's own search is the
# check. For a `false` from the fast path, release builds never search, so the model (a reading of the
# search) is the only check.
#   julia +1.14.0-rc1 fastpath.jl <universe>      (universe names as in difftest.jl)
include(get(ENV, "DIFFTEST", joinpath(@__DIR__, "difftest.jl")))

function obvious(x, y)
    r = Ref{Cint}(2)
    d = ccall(:jl_obvious_subtype, Cint, (Any, Any, Ptr{Cint}), x, y, r)
    d == 0 ? nothing : r[] == 1
end
function full_search(x, y)   # the search, with the fast path's `true` not taken
    n = ccall(:jl_subtype_env_size, Cint, (Any,), y)
    n == 0 && return nothing
    env = Vector{Any}(undef, n)
    ccall(:jl_subtype_env, Cint, (Any, Any, Ptr{Any}, Cint), x, y, env, n) != 0
end

function universe(which)
    name, seed = occursin(':', which) ? (split(which, ':')[1], parse(Int, split(which, ':')[2])) : (which, nothing)
    name == "sig" && return sig_universe()
    f = getfield(Main, Symbol(name, "_universe"))
    seed === nothing ? f() : f(seed)
end

function main_fastpath()
    which = get(ARGS, 1, "sig")
    U = universe(which)
    N = length(U)
    n_true = n_false = n_true_searched = 0
    true_changed = Tuple{Int,Int}[]       # fast path true, Julia's full search false
    false_vs_model = Tuple{Int,Int}[]     # fast path false, the model's search true
    true_vs_model = Tuple{Int,Int}[]      # fast path true, no env possible, the model false
    for i in 1:N, j in 1:N
        x, y = U[i], U[j]
        o = try obvious(x, y) catch; nothing end
        o === nothing && continue
        if o
            n_true += 1
            f = full_search(x, y)
            if f === nothing
                model_sub(x, y) === false && push!(true_vs_model, (i, j))
            else
                n_true_searched += 1
                f || push!(true_changed, (i, j))
            end
        else
            n_false += 1
            model_sub(x, y) === true && push!(false_vs_model, (i, j))
        end
    end
    println(VERSION, ", universe ", which, ", pairs ", N * N)
    println("fast path definite: true ", n_true, " (", n_true_searched, " rechecked by Julia's search), false ", n_false)
    println("fast path true, Julia's full search false: ", length(true_changed))
    println("fast path true (no env to ask for), model false: ", length(true_vs_model))
    println("fast path false, model true: ", length(false_vs_model))
    for (label, l) in (("true/search", true_changed), ("true/model", true_vs_model), ("false/model", false_vs_model))
        for (i, j) in first(sort(l, by = ((i, j),) -> length(string(U[i], U[j]))), 5)
            println("  ", label, ": ", U[i], "  <:  ", U[j], "   julia <: ", julia_sub(U[i], U[j]))
        end
    end
end
main_fastpath()
