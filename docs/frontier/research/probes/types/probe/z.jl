a=Tuple{T,S} where {T<:Int,S<:Int}; b=Tuple{Int,Int}; c=Tuple{T,T} where T
println((a<:b,b<:c,a<:c, a==b))
ms=Base.morespecific
x=Tuple{Any, Union{Tuple{T,S},S}} where {T<:Integer,S<:Integer}
y=Tuple{T, Union{Float64,Int64,Tuple{S,S}}} where {T,S<:Real}
z=Tuple{S,T} where {T<:Integer,S}
println((ms(x,y),ms(y,z),ms(z,x)))
m1(a, b::Union{Tuple{T,S},S}) where {T<:Integer,S<:Integer}=1
m1(a::T, b::Union{Float64,Int64,Tuple{S,S}}) where {T,S<:Real}=2
m1(a::S, b::T) where {T<:Integer,S}=3
println(try m1(1,1) catch e typeof(e) end)
println(try m1(1,(1,1)) catch e typeof(e) end)
