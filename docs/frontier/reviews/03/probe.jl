# RFC 03 review: what Julia lets a program observe of its heap. Run with Julia 1.14.0-rc1 (juliaup: julia +1.14.0-rc1).
v = Any[]; push!(v, v); println(v)
mutable struct M; x::Int; end
a = M(1); b = M(1)
println(objectid(a) == objectid(b), " ", a === b)
println(objectid((1,2)) == objectid((1,2)))
# objectid of an immutable is a structural hash
println(objectid(1) == hash(1) , " ", objectid(1))
# does objectid of a freed object get reused? (address reuse)
ids = Set{UInt}()
reuse = 0
for i in 1:200000
    o = M(i)
    id = objectid(o)
    if id in ids; global reuse += 1; end
    push!(ids, id)
    if i % 1000 == 0; GC.gc(false); end
end
println("objectid reuse after GC: ", reuse)
println("summarysize: ", Base.summarysize(Any[1,2,3]))
# WeakRef
w = WeakRef(M(5)); GC.gc(); println("weakref after gc: ", w.value === nothing)
# finalizer
fin = Ref(0); let o = M(3); finalizer(x -> (fin[] += 1), o); end; GC.gc(); GC.gc(); println("finalizers run: ", fin[])
# Dict order with mutable keys
d = Dict(M(i) => i for i in 1:5); println(collect(values(d)))
# === on an immutable compares its fields; a mutable field by identity
struct I; x::Int; r::M; end
println("immutable ===: ", I(1, a) === I(1, a), " ", I(1, a) === I(1, b))
