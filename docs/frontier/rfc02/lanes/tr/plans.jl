# plans.jl FILE names: which loops could be the lanes, at what cost by our rule, and why not the others.
include("run.jl"); include(joinpath(pwd(), ARGS[1]))
for n in ARGS[2:end]
    M = getfield(LoopSet, Symbol(n)); t = Run.translate(M.f, Base.typesof(M.args(64)...))
    for (k, d) in enumerate(t.loops)
        d === nothing && (println(n, "#", k, " no: ", t.whys[k]); continue)
        L = d.loop.piece.unit.loops; depth(l) = (c = 0; while l != 0; c += 1; l = L[l].parent; end; c)
        println(n, "#", k, " picked ", d.B, "  ", join(["$(b)(depth $(b == 0 ? 0 : depth(b))): $(round(Int, p.cost)), serial $(count(startswith(r"\d+: SER"), p.text))" for (b, p) in d.all], "; "), "\n      ", join(d.whys, "\n      "))
    end
end
