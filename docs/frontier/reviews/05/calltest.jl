# Does the spec that RFC 05 proposes accept the calls that rc1 runs? Random functions of one method, called with the types
# of random values. For each call: rc1's `<:`, `hasmethod` (the method lookup, which also asks `obviously_disjoint`), and
# the spec's verdict.
#
#   julia -O1 --startup-file=no calltest.jl SEED METHODS                    on rc1
#   path/to/julia ... calltest.jl SEED METHODS answers > other.txt          what another build runs, for the next line
#   julia -O1 --startup-file=no calltest.jl SEED METHODS other.txt          adds that to each count
#
# The bounds of a variable are drawn without regard to each other. The spec gives up on declared bounds that nothing
# satisfies, and says no when the bounds mention another variable and can't hold with these arguments (#926). Where rc1 runs
# the method and the spec says no, oracle.jl looks for values of the variables that satisfy everything: `right` means that it
# finds none, `wrong` that it does. The first version came from the review of 2026-12-24.
using Random
const DRAW = Xoshiro(parse(Int, ARGS[1])); const METHODS = parse(Int, ARGS[2])
const ANSWERS = length(ARGS) > 2 && ARGS[3] == "answers"
const OTHER = length(ARGS) > 2 && !ANSWERS ? Set(l for l in eachline(ARGS[3]) if startswith(l, "RUNS")) : nothing
ANSWERS || include(joinpath(@__DIR__, "oracle.jl"))
Base.Experimental.@compiler_options compile=min optimize=0 infer=false
r(v) = rand(DRAW, v)
const BOUNDS = Any[Int, String, Float64, Real, Integer, AbstractString, Number, Union{Int,String}, Union{Int,Float64}, Any, Tuple{Int}, Ref{Int}]
const ARGUMENTS = Any[Int, String, Float64, Tuple{Int}, Base.RefValue{Int}, Base.RefValue{String}, Bool, Tuple{Int,Int}, Tuple{}, Type{Int}, Base.RefValue{Any}]
function variable(i, vs)
    bound(none) = (k = r(1:6); k <= 3 ? none : k == 4 && !isempty(vs) ? r(vs) : r(BOUNDS))
    TypeVar(Symbol(:T, i), bound(Union{}), bound(Any))
end
function slot(vs, d)
    k = r(1:8)
    k <= 3 ? r(vs) : k == 4 ? Ref{r(vs)} : k == 5 ? Union{r(vs),r(BOUNDS)} : k == 6 && d > 0 ? Tuple{slot(vs, d - 1),slot(vs, d - 1)} :
        k == 7 ? Type{r(vs)} : r(BOUNDS)
end
written(t) = t isa TypeVar ? t.name : !Base.has_free_typevars(t) ? t : t isa Union ? Expr(:curly, :Union, written(t.a), written(t.b)) :
    Expr(:curly, t.name === Base.typename(Ref) ? :Ref : t.name === Tuple.name ? :Tuple : :Type, map(written, t.parameters)...)
function spec(x, y)
    foreach(k -> FEATURES[k] = false, PROPOSED)
    a = try verdict(x, y; budget = 1_000_000) catch err; err isa Unsupported ? :gave_up : rethrow() end
    foreach(k -> FEATURES[k] = true, PROPOSED)
    a
end
function main_calltest()
    c = Dict{String,Int}("runs_spec_no_right" => 0, "runs_spec_no_wrong" => 0); ex = Dict{String,String}(); calls = 0
    for i in 1:METHODS
        vs = TypeVar[]
        for j in 1:r(1:3); push!(vs, variable(j, vs)); end
        body = Any[slot(vs, 1) for _ in 1:r(1:3)]
        f = Symbol(:f, i)
        slots = [Expr(:(::), Symbol(:x, j), written(b)) for (j, b) in enumerate(body)]
        bounds = [Expr(:comparison, written(v.lb), :(<:), v.name, :(<:), written(v.ub)) for v in vs]
        F = try Core.eval(Main, Expr(:function, Expr(:where, Expr(:call, f, slots...), bounds...), 1)) catch; continue end
        sig = only(Base.invokelatest(methods, F)).sig
        for j in 1:12
            x = Any[r(ARGUMENTS) for _ in body]; calls += 1
            runs = Base.invokelatest(hasmethod, F, Tuple{x...}); line = "RUNS $i $j $(Tuple{x...})"
            ANSWERS && (runs && println(line); continue)
            q = Tuple{typeof(F),x...}; below, v = q <: sig, spec(q, sig)
            key = string(runs ? "runs" : below ? "below_only" : "neither", "_spec_", v)
            if runs && v === :no
                w = judge(q, sig, false); key = string(key, "_", w === :open ? "right" : w === :refuted ? "wrong" : w)
            end
            OTHER === nothing || (key = string(key, line in OTHER ? "_other_runs" : "_other_not"))
            c[key] = get(c, key, 0) + 1; s = "$q  <:  $sig"
            (!haskey(ex, key) || length(s) < length(ex[key])) && (ex[key] = s)
        end
    end
    ANSWERS && return
    println("RESULT calls seed ", ARGS[1], " calls ", calls, " ", join(("$k $(c[k])" for k in sort!(collect(keys(c)))), " "), " end 0")
    for k in sort!(collect(keys(ex)))
        startswith(k, "neither_spec_no") || startswith(k, "runs_spec_yes") || println("  ", k, ": ", first(ex[k], 300))
    end
end
main_calltest()
