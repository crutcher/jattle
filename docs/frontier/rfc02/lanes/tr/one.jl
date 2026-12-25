include("run.jl"); include(joinpath(pwd(), ARGS[1])); M = getfield(LoopSet, Symbol(ARGS[2])); a = M.args(parse(Int, ARGS[3])); T = Base.typesof(a...)
t = Run.translate(M.f, T); d = t.loops[1]; println("made ", t.whys, " ", typeof(d.loop)); foreach(println, d.loop.prog.text[1:min(end, 60)])
println([(k, length(x)) for (k, x) in enumerate(a) if x isa Array]); println(first(string(t.f(a...)), 200))
