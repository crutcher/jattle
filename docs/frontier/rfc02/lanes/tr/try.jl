include("run.jl"); include(joinpath(pwd(), "set/set.jl")); M = LoopSet.ChiSquareTest; a = M.args(1000)
ci, rt = code_typed(M.f, Base.typesof(a...))[1]; p = Top.pieces(ci, ())[1]; q = Lower.program(p.unit, p.loop, Int[])
Bs = Gen.candidates(q); g, rs = Gen.generate(q, Run.names(), 6)
for (i, v) in sort(collect(Gen.DUP); by=x -> (-length(x[2]), x[1]))[1:18]; x = q.n[i]; println("%$i ", x.op, " ", x.args, " x", length(v), " ", v[1:min(end, 4)]); end
