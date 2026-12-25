# Compares the prelude with rc1's own C code: `julia -O1 --startup-file=no prelude/test.jl`
include("Prelude.jl")
const it = Base.iterate
lists = Any[(1:3,), ([1, "a", nothing],), ((1, 2), 3:4, Core.svec(5, 6)), ("héllo",), (Dict(1 => 2),), ((a = 1, b = "x"),), (Memory{Any}(undef, 0), 1:0), (Iterators.filter(isodd, 1:9), (), [2.5])]
n = 0
for f in (tuple, vcat, (x...) -> length(x)), args in lists
    a = Core._apply_iterate(it, f, args...); b = Prelude.splat(it, f, args...)
    isequal(a, b) && typeof(a) === typeof(b) || error("splat: ", f, " ", args, " gives ", b, ", not ", a)
    global n += 1
end
mutable struct Box; @atomic a::Int; b::Any; end
for (op, v) in ((+, 3), (-, 5), (max, 100))
    x = Box(7, "s"); y = Box(7, "s")
    a = modifyfield!(x, :a, op, v, :sequentially_consistent); b = Prelude.modify_field(y, :a, op, v, :sequentially_consistent)
    (a[1], a[2], x.a) === (b[1], b[2], y.a) || error("modify_field: ", (a, x.a), (b, y.a))
    m = Memory{Int}(undef, 2); m .= 7; k = copy(m)
    a = Core.memoryrefmodify!(memoryref(m, 2), op, v, :not_atomic, true); b = Prelude.modify_memory(memoryref(k, 2), op, v, :not_atomic, true)
    (a[1], a[2], m[2]) === (b[1], b[2], k[2]) || error("modify_memory")
    global n += 2
end
bad(args...) = try; Core._apply_iterate(it, tuple, args...); catch e; typeof(e); end
bad2(args...) = try; Prelude.splat(it, tuple, args...); catch e; typeof(e); end
for a in ((nothing,), (:x,), (sin,)); bad(a...) === bad2(a...) || error("errors differ: ", a, bad(a...), bad2(a...)); global n += 1; end
# finalizers: the same order as rc1's own
mutable struct Thing; n; end
heard = Any[]; ours = Any[]
let a = Thing(1), b = Thing(2), a2 = Thing(1), b2 = Thing(2)
    for i in 1:3; finalizer(x -> push!(heard, (i, x.n)), a); finalizer(x -> push!(heard, (i, x.n)), b); end
    for i in 1:3; Prelude.add_finalizer(x -> push!(ours, (i, x.n)), a2); Prelude.add_finalizer(x -> push!(ours, (i, x.n)), b2); end
    finalize(b); Prelude.finalize_object(b2); finalize(b); Prelude.finalize_object(b2); finalize(a); Prelude.finalize_object(a2)
end
isequal(heard, ours) && length(ours) == 6 || error("finalizers: ", heard, " ", ours)
println(n + 1, " comparisons, all equal")
