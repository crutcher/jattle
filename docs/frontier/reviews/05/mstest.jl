# Compares specificity.jl with rc1's `Base.morespecific`, and with specificity over the RFC's `<:`.
#   julia +1.14.0-rc1 -O1 --startup-file=no mstest.jl methods k/n        every ordered pair of rc1's methods of one function
#   ... mstest.jl <universe> [k/n]                                       difftest.jl's random types: sig, deep:7, vararg:1, ...
#   ... mstest.jl tests [k/n]                                            what test/specificity.jl asks (needs JULIA_SRC)
const WHAT = ARGS[1]; const PART = length(ARGS) > 1 ? Tuple(parse.(Int, split(ARGS[2], '/'))) : (1, 1)
if WHAT == "tests"
    copy!(ARGS, ["specificity", "1/1000000"]); include(joinpath(@__DIR__, "harvest.jl"))
elseif WHAT == "methods"
    for l in readdir(Sys.STDLIB); try Core.eval(Main, Meta.parse("import $l")) catch; end; end
    include(joinpath(@__DIR__, "model.jl")); using .SubModel
else
    include(joinpath(@__DIR__, "envtest.jl"))
end
include(joinpath(@__DIR__, "specificity.jl"))
Base.Experimental.@compiler_options compile=min optimize=0 infer=false
@nospecialize
function eachpair(f)
    if WHAT == "methods"
        by = Dict{Any,Vector{Any}}()
        Base.visit(m -> push!(get!(by, Base.unwrap_unionall(m.sig).parameters[1], Any[]), m.sig), Core.methodtable)
        for k in sort!(collect(keys(by)); by = string), a in by[k]
            f(Any[a], by[k])
        end
    elseif WHAT == "tests"
        for (a, b) in RECORDED; a isa Type && b isa Type && (f(Any[a], Any[b]); f(Any[b], Any[a])); end
    else
        U = universe(WHAT); foreach(a -> f(Any[a], U), U)
    end
end
model(a, b) = try more_specific(a, b) catch e; e isa GaveUp ? e : :throws end
rc1(a, b) = try Base.morespecific(a, b) catch; :throws end      # it can: see new-bugs.md
function main()
    c = Dict{String,Int}(); ex = Dict{String,Vector{String}}(); turn = 0
    note(k, a, b) = (c[k] = get(c, k, 0) + 1; v = get!(ex, k, String[]); push!(v, "$a   ?   $b"); length(v) > 60 && (sort!(v; by = length); resize!(v, 20)))
    count!(k) = c[k] = get(c, k, 0) + 1
    foreach(count!, ("differs", "changed")); c["differs"] = c["changed"] = 0
    eachpair() do as, bs
        (turn += 1; mod1(turn, PART[2]) == PART[1]) || return
        a = as[1]
        for b in bs
            a === b && continue
            count!("pairs")
            j = rc1(a, b)
            j === false && Specificity.disjoint(a, b) && (count!("disjoint"); continue)
            j === true ? count!("yes") : j === :throws && note("throws", a, b)
            m = model(a, b)
            m === j || note("differs", a, b)
            foreach(k -> FEATURES[k] = false, PROPOSED)
            s = model(a, b)
            foreach(k -> FEATURES[k] = true, PROPOSED)
            s === j || note(s isa GaveUp ? "gave_up" : "changed", a, b)
        end
    end
    println("RESULT ", WHAT, " ", join(("$k $(c[k])" for k in sort!(collect(keys(c)))), " "), " end 0")
    for k in ("differs", "changed", "gave_up", "throws"), s in first(sort!(get(ex, k, String[]); by = length), 5); println("  ", k, ": ", first(s, 400)); end
end
Base.invokelatest(main)
