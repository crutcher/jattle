# Reruns the RFC 05 Evidence table on the reference Julia.
println(VERSION)
s(n, f) = println(n, " => ", try repr(f()) catch e; "THROWS " * sprint(showerror, e)[1:min(end,200)] end)
struct S{T<:Integer} end
s("(S{T} where T) <: S", () -> (S{T} where T) <: S)
s("(Tuple{T} where String<:T<:Int) <: Union{}", () -> (Tuple{T} where String<:T<:Int) <: Union{})
a = Tuple{T,S} where {T<:Int,S<:Int}; b = Tuple{Int,Int}; c = Tuple{T,T} where T
s("a<:b, b<:c, a<:c, a==b", () -> (a<:b, b<:c, a<:c, a==b))
s("Tuple{Number,Number} <: (Tuple{T,T} where T>:Number)", () -> Tuple{Number,Number} <: (Tuple{T,T} where T>:Number))
s("Tuple{Number,Number} <: (Tuple{T,T} where T)", () -> Tuple{Number,Number} <: (Tuple{T,T} where T))
g(x::Union{Int,T}) where T = T
s("g(1)", () -> g(1))
try g(1) catch e; println("g(1) error: ", e) end
I = typeintersect(Tuple{Ref{Ref},Ref}, Tuple{S,Ref{S}} where S)
s("typeintersect(Tuple{Ref{Ref},Ref}, Tuple{S,Ref{S}} where S)", () -> I)
s("Tuple{Ref{Ref},Ref{Int}} <: I", () -> Tuple{Ref{Ref},Ref{Int}} <: I)
s("Tuple{Ref{Ref},Ref{Int}} <: second", () -> Tuple{Ref{Ref},Ref{Int}} <: (Tuple{S,Ref{S}} where S))
s("I <: second", () -> I <: (Tuple{S,Ref{S}} where S))
struct P{A,B} end
Neg(T) = Ref{>:T}
Kappa(T) = P{Y,<:Neg(Y)} where Y>:T
const Theta = P{Z,<:Neg(Kappa(Z))} where Z
s("Kappa(Theta) <: Theta", () -> Kappa(Theta) <: Theta)
s("struct V <: AbstractVector{V}", () -> (Core.eval(Main, :(struct V <: AbstractVector{V} end)); supertype(V)))
