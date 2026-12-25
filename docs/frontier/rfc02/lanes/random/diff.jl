# diff.jl GENERATOR SEED N V: where one random loop differs.
const GEN = ARGS[1]; const A_ = parse.(Int, ARGS[2:4]); empty!(ARGS); push!(ARGS, GEN, "none"); include("rnd.jl")
src, mk = randomloop(A_[1]); f = Core.eval(Main, Meta.parse("let; " * src * "; end")); a = mk(A_[2], A_[3]); b = mk(A_[2], A_[3]); t = Run.translate(f, Base.typesof(a...))
x = outcome(f, a); y = outcome(t.f, b); println(x[1], " | ", y[1], "  lanes ", [d === nothing ? -1 : d.loop.lanes for d in t.loops])
for k in eachindex(a); u, v = x[2][k], y[2][k]; u isa Array || continue; q = findall(i -> !isequal(u[i], v[i]), eachindex(u)); isempty(q) || println("array ", k, ": ", length(q), " places, ", [(CartesianIndices(u)[i].I, u[i], v[i]) for i in first(q, 4)]); end
