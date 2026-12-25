# rule.jl FILE [names]: every recursion that a loop of the set reaches, and what the rule for frames says of it.
include("run.jl"); include(joinpath(pwd(), ARGS[1])); @isdefined(LoopSet) || (const LoopSet = LoopSealed); using .Graph: codeof, mitype, writer
function callees(mi); try ci = Base.code_typed_by_type(mi.specTypes)[1][1]; [mitype(st) for (i, st) in enumerate(ci.code) if st isa Expr && st.head === :invoke && ci.ssavaluetypes[i] !== Union{}]; catch; []; end; end
function reach(mi, seen=Any[]); for c in callees(mi); c in seen || (push!(seen, c); reach(c, seen)); end; seen; end
for M in LoopSet.ENTRIES; n = string(nameof(M)); length(ARGS) > 1 && !(n in ARGS[2:end]) && continue
    ci, _ = code_typed(M.f, Base.typesof(M.args(64)...))[1]; seen = Any[]
    for (i, st) in enumerate(ci.code); st isa Expr && st.head === :invoke && ci.ssavaluetypes[i] !== Union{} && (m = mitype(st); m in seen || (push!(seen, m); reach(m, seen))); end
    for m in unique(x -> x.def.name, [m for m in seen if m in reach(m)]); w = writer(m); println(rpad(n, 18), rpad(string(m.def.module, ".", m.def.name), 40), w === nothing ? "may share a frame" : "refused: $w", any(h -> true, codeof(m)[1].heads) ? "  (read as a loop: every call of itself is the last thing it does, or it has a loop)" : ""); end
end
