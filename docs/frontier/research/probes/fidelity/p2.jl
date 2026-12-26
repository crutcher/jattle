println(2.0^-3, " ", 1.1^30, " ", 1.1^30.0, " ", foldl(*,fill(1.1,30)), " ", 2^-2, " ", Float32(1)/3, " ", Float16(1)/3)
x=1.1; n=30; println(x^n)
for v in (NaN, -NaN, 0.0/0.0) println(reinterpret(UInt64,v), " ", reinterpret(UInt64, v+1.0), " ", reinterpret(UInt64, min(v,1.0)), " ",reinterpret(UInt64, abs(v))) end
f()=reinterpret(UInt64,Inf-Inf); println(f(), " ", reinterpret(UInt64, Base.inferencebarrier(Inf)-Base.inferencebarrier(Inf)))
