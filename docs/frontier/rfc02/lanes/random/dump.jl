# dump.jl FILE NAME [which arguments]: the graph of a loop: its events with their guards, and the operations that they use.
include("../tr/run.jl"); include(joinpath(pwd(), ARGS[1]))
M = getfield(LoopSet, Symbol(ARGS[2])); a = M.args(7); ci, _ = code_typed(M.f, Base.typesof(a...))[1]
for (k, p) in enumerate(Run.Top.pieces(ci, Base.method_instance(M.f, Base.typesof(a...)).sparam_vals))
    p.why == "" || (println("piece $k: ", p.why); continue); u = p.unit; seen = Set{Int}(); todo = Int[]
    for id in sort(collect(keys(u.loops))); L = u.loops[id]; println("loop $id in $(L.parent), exits $(L.exits), phi $(L.phi) from $(L.init) next $(L.next)"); append!(todo, L.phi, L.next, L.init)
        for it in L.items; println("   ", it.seq, " ", it.kind, " ", it.guard, " ", it.what); append!(todo, [g[1] for g in it.guard]); it.kind === :store && append!(todo, [it.what[2]; [v[2] for v in it.what[3]]]); end; end
    while !isempty(todo); i = pop!(todo); i in seen && continue; push!(seen, i); append!(todo, u.nodes[i].args); end
    for i in sort(collect(seen)); n = u.nodes[i]; println("  %$i = $(n.op) $(n.args) $(n.imm) :: $(n.ty) in $(n.scope)"); end
end
