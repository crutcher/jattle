# show.jl FILE NAME [loop]: what the translator makes of a loop: operations, choices with their costs, and the program.
include("run.jl"); include(joinpath(pwd(), ARGS[1])); @isdefined(LoopSet) || (const LoopSet = LoopSealed)
M = getfield(LoopSet, Symbol(ARGS[2])); T = Base.typesof(M.args(64)...)
ci = code_typed(M.f, T)[1][1]
for (k, p) in enumerate(Top.pieces(ci, Base.method_instance(M.f, T).sparam_vals))
    length(ARGS) > 2 && ARGS[3] != "0" && string(k) != ARGS[3] && continue
    println("== piece $k ", p.why)
    if get(ENV, "NODES", "") != ""; Top.show_unit(stdout, p.unit); end
    p.why == "" || continue
    try
        d = Run.make(ci, p, nothing, haskey(ENV, "FORCE") ? parse(Int, ENV["FORCE"]) : nothing)
        println("lanes: loop $(d.B); costs: ", join(["$(x[1]) => $(round(Int, x[2].cost))" for x in d.all], ", "), "  ", join(d.whys, " | "))
        foreach(println, d.prog.text)
    catch e; println(sprint(showerror, e)); get(ENV, "TRACE", "") == "" || Base.show_backtrace(stdout, catch_backtrace()); println(); end
end
