w = nothing
mutable struct M; x::Int; end
function f() m=M(1); WeakRef(m) end
r=f(); GC.gc(); GC.gc(); println(r.value === nothing)
let d=Dict(); k=[1]; d[k]=1; push!(k,2); println(haskey(d,k), " ", haskey(d,[1,2])) end
a=[1,2,3]; println(a == [1,2,3], " ", a === [1,2,3])
m=M(1); println(finalizer(x->println("fin"), m) === m)
try; finalizer(x->1, 1) catch e; println(e) end
mutable struct C; const a::Int; b; @atomic c::Int; end
c=C(1,2,3); try; c.a=2 catch e; println(e) end
try; c.c=2 catch e; println(e) end
try; Ref{Any}()[] catch e; println(e) end
mutable struct U; a; b; U()=new(); end; println(U(), " ", isdefined(U(),:a)); 
struct P; a; b; P()=new(); end; println(P())
struct Q; a::Int; P2; Q()=new(); end; println(Q().a isa Int)
s = Set{Any}(); println(pointer_from_objref(M(1)) isa Ptr)
