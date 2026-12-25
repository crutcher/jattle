include("run.jl"); include(joinpath(pwd(), "set/mini3.jl"))
for (n, N) in (("Throws", 7), ("Endless", 1), ("Tree", 1), ("Tree", 7)); M = getfield(LoopSet, Symbol(n)); a = M.bad(N); b = M.bad(N); t = Run.translate(M.f, Base.typesof(a...))
  r = try M.f(a...) catch e; e end; s = try t.f(b...) catch e; e end
  println(n, " ", N, "\n  ", first(string(r), 80), " | ", first(string(s), 80), "\n  ", a[1], "\n  ", b[1]); end
