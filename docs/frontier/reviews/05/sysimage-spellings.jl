# Does "first spelling wins" depend on instantiations Julia's system image already holds? (RFC 05 review)
# Look through the applied-type caches for parameters that have another `==` spelling.
tns = Any[]
for m in (Base, Core), s in names(m; all = true)
    isdefined(m, s) || continue
    x = getfield(m, s)
    x isa Type || continue
    u = Base.unwrap_unionall(x)
    u isa DataType && !isempty(u.parameters) && push!(tns, u.name)
end
tns = unique(tns)
hits = Any[]
for tn in tns
    for c in (tn.cache, tn.linearcache)
        c isa Core.SimpleVector || continue
        for t in c
            t isa DataType || continue
            any(p -> p isa UnionAll || (p isa Union && any(q -> q isa DataType && q.name === Tuple.name, Base.uniontypes(p))), t.parameters) && push!(hits, t)
        end
    end
end
println(length(tns), " type names; ", length(hits), " cached instantiations with a UnionAll or union-of-tuples parameter")
foreach(println, first(hits, 15))
# One test: rebuild a cached one with its UnionAll parameter alpha-renamed, and see which spelling prints.
for t in hits
    i = findfirst(p -> p isa UnionAll, t.parameters)
    i === nothing && continue
    p = t.parameters[i]
    v = TypeVar(Symbol(string(p.var.name), "′"), p.var.lb, p.var.ub)
    q = UnionAll(v, p{v})
    q == p && q !== p || continue
    ps = collect(Any, t.parameters); ps[i] = q
    t2 = Core.apply_type(t.name.wrapper, ps...)
    println("cached: ", t, "\nbuilt with ", q, " as parameter ", i, ": ", t2, "   === cached: ", t2 === t)
    break
end
# A union-of-tuples parameter the system image already holds, asked for in its other spelling first.
t = AbstractVector{Tuple{Union{Nothing,Symbol},String}}
println("asked for AbstractVector{Tuple{Union{Nothing,Symbol},String}}, got: ", t)
t = Vector{Tuple{Union{Nothing,Symbol},String}}
println("asked for Vector{Tuple{Union{Nothing,Symbol},String}}, got: ", t)
