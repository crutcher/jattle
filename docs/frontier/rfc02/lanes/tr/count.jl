# count.jl FILE names: how long the programs are: instructions, those on columns, registers.
include("run.jl"); include(joinpath(pwd(), ARGS[1]))
for n in ARGS[2:end]; M = getfield(LoopSet, Symbol(n)); a = M.args(1000); t = Run.translate(M.f, Base.typesof(a...)); try t.f(a...) catch end
    for d in t.loops; d === nothing && continue; p = d.loop.prog; println(rpad(n, 20), " lanes ", d.loop.lanes, " instructions ", length(p.text), " on columns ", count(contains(" v_") ∘ (x -> x[1:min(end, 12)]), p.text), " numbers ", p.ns, " bits ", p.nb, " columns ", p.nv, " cost ", round(Int, p.cost)); end; end
