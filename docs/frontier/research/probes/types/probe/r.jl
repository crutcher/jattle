s(n,x)=println(n," => ",x)
# sparams under equality
f(::Type{T}) where T = T
s("sparam eq spelling", f(Union{Tuple{Int},Tuple{String}}))
g(x::Ref{T}) where T = T
s("g1", g(Ref{Tuple{Union{Int,String}}}(("a",))))
s("g2", g(Ref{Union{Tuple{Int},Tuple{String}}}(("a",))))
h(x::Tuple{Vararg{Union{T,Nothing}}}) where T = @isdefined(T) ? T : :undef
s("h1", h((1,nothing))); s("h2", h((nothing,))); 
j(x::Union{Vector{T},Vector{S}}) where {T,S} = (@isdefined(T), @isdefined(S))
s("j", j(Int[]))
k(x::T, y::Ref{>:T}) where T = T
s("k", k(1, Ref{Real}(1)))
# generate specificity cycle
x=Tuple{T, Vararg{T}} where T<:Integer
y=Tuple{Integer, Vararg{String}}
z=Tuple{Integer, Vararg{Union{Int,String}}}
p(a::T, b::T...) where T<:Integer = 1
p(a::Integer, b::String...) = 2
p(a::Integer, b::Union{Int,String}...) = 3
for args in ((1,),(1,1),(1,"a"),(true,))
  s("p$args", try p(args...) catch e e isa MethodError ? :MethodError : e end)
end
s("subtype cube", nothing)
U=Union{Int8,Int16,Int32,Int64,UInt8,UInt16,UInt32,UInt64}
for n in (4,6,8)
  A=NTuple{n,U}
  R=Union{NTuple{n,Signed}, NTuple{n,Unsigned}}
  t=@elapsed r=(A<:R)
  s("n=$n", (r,t))
end
# Ghelli-like loop from PLDI 2024
