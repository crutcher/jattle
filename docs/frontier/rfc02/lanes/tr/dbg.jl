include("run.jl"); include(joinpath(pwd(), ARGS[1])); M = getfield(LoopSet, Symbol(ARGS[2])); a = M.args(64); T = Base.typesof(a...)
t = Run.translate(M.f, T; only=:order); d = t.loops[1]
for n in (64, 8, 7, 1)
  a = M.args(n); println(n, map(x -> x isa Array ? size(x) : x, a)); flush(stdout); r = t.f(a...); println(first(string(r), 100), " ", isequal(r, M.f(M.args(n)...))); flush(stdout)
end
