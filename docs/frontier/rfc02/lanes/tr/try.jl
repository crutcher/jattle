include("run.jl"); include(joinpath(pwd(), "set/set.jl")); M = LoopSet.PNorm; a = M.args(64); t = Run.translate(M.f, Base.typesof(a...))
try; println(t.f(a...), " ", M.f(a...)); catch e; showerror(stdout, e); Base.show_backtrace(stdout, catch_backtrace()); end
