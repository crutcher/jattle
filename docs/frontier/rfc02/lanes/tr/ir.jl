# ir.jl FILE NAME: Julia's code after the surgery.
include("run.jl"); include(joinpath(pwd(), ARGS[1])); M = getfield(LoopSet, Symbol(ARGS[2])); T = Base.typesof(M.args(64)...)
println(T); t = Run.translate(M.f, T); println(t.whys); println(code_typed(t.f)[1])
