include("run.jl"); include(joinpath(pwd(), ARGS[1])); const M = getfield(LoopSet, Symbol(ARGS[2])); const N = parse(Int, ARGS[3])
let a = M.args(N), b = M.args(N), t = Run.translate(M.f, Base.typesof(a...); only=Symbol(get(ENV, "ONLY", "order")))
    r = try M.f(a...) catch e; e end; s = try t.f(b...) catch e; e end
    for (k, (x, y)) in enumerate(zip((a..., r), (b..., s))); x isa AbstractArray && y isa AbstractArray || (println(k, " ", first(string(x), 90), " | ", first(string(y), 90)); continue)
        d = findall(i -> !isequal(x[i], y[i]), eachindex(x)); println(k, " ", typeof(x), size(x), " differ: ", length(d), " first ", first(d, 6), " ", [(x[i], y[i]) for i in first(d, 3)]); end
end
