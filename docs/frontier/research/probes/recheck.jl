a = Tuple{T,S} where {T<:Int,S<:Int}; b = Tuple{Int,Int}; c = Tuple{T,T} where T
println("a<:b ", a<:b, " b<:c ", b<:c, " a<:c ", a<:c)
f(x::Int)=1; f(x::Float64)=2; f(x::Bool)=3
h(x)=f(Any[x][1])
println(map(h, Int[]))
f(x::String)=4
println(map(h, Int[]))
println(accumulate((a,b)->a>1 ? 1.5 : a+b, [1,2]))
println(Dict(:zeta=>1,:alpha=>2,:beta=>3,:gamma=>4))
c2 = "a\xff"[2]; println(reinterpret(UInt32, c2) == 0xff000000)
