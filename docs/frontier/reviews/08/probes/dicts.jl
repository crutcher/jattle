# Orders and hashes that come from hash or objectid.
d = Dict("a"=>1, "b"=>2, "c"=>3, "d"=>4, "e"=>5, "f"=>6, "g"=>7, "h"=>8); println(d)
println(Dict(1=>:a, 2=>:b, 30=>:c, 400=>:d, -5=>:e))
println(Dict(:x=>1, :y=>2, :z=>3, :alpha=>4, :beta=>5))
println(Set([1.5, 2.5, 3.5, -0.0, 0.0, NaN]))
println(Dict((1,2)=>"t", (3,4)=>"u", (5,6)=>"v"))
struct P; x::Int; end
println(Dict(P(1)=>1, P(2)=>2, P(3)=>3, P(4)=>4))
println(hash(P(1)), " ", hash(:abc), " ", hash("abc"), " ", hash((1, 2)), " ", hash(Int), " ", hash(P))
println(objectid(:abc), " ", objectid(Int), " ", objectid(P), " ", objectid(P(1)), " ", objectid("x"))
mutable struct M; x::Int; end
ms = [M(i) for i in 1:8]
println("mutable-key order ", [k.x for k in keys(Dict(m => m.x for m in ms))])
println("mutable objectid  ", objectid(ms[1]) == objectid(ms[1]), " ", hash(ms[1]) == hash(ms[1]))
println(IdDict(1=>2, "a"=>3, :b=>4))
