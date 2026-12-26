s(n,x)=println(n," => ",x)
struct S{T<:Integer} end
s("(S{T} where T) <: S", (S{T} where T) <: S)
s("empty tuple type <: Bottom", (Tuple{T} where String<:T<:Int) <: Union{})
s("that isa nothing?; typeintersect", typeintersect(Tuple{T} where String<:T<:Int, Tuple{Any}))
s("same name ===", (Vector{T} where T<:Real) === (Vector{T} where T<:Real))
a=TypeVar(:T); b=TypeVar(:T)
s("two TypeVars ===", UnionAll(a,Vector{a}) === UnionAll(b,Vector{b}))
s("eq vs egal in invariant", (Ref{Tuple{Union{Int,String}}} == Ref{Union{Tuple{Int},Tuple{String}}}, Ref{Tuple{Union{Int,String}}} === Ref{Union{Tuple{Int},Tuple{String}}}, Ref{Tuple{Union{Int,String}}}(("a",)) isa Ref{Union{Tuple{Int},Tuple{String}}}))
struct V <: AbstractVector{V} end
s("self super", supertype(V))
abstract type F{T} end
s("expansive", try (@eval struct E{T} <: F{E{Vector{T}}} end; (supertype(E{Int}), supertype(supertype(E{Int}).parameters[1]))) catch e sprint(showerror,e) end)
s("triangular diag", (Tuple{Int,Int} <: Tuple{T,T} where T>:Number, Tuple{Number,Number} <: Tuple{T,T} where T>:Number))
s("lb diag", Tuple{Int,String} <: Tuple{T,T} where T>:Union{Int,String})
s("split diag", Tuple{Union{Int,String},Union{Int,String}} <: Union{Tuple{T,T} where T, Tuple{Int,String}, Tuple{String,Int}})
s("exists split", Tuple{Union{Int,String}} <: (Tuple{T} where T<:Union{Int,String}))
s("Ref exists", (Tuple{Ref{Union{Int,String}}} <: Tuple{Ref{T}} where T<:Union{Int,String}))
s("lb<ub invalid", (Vector{T} where Int<:T<:String))
# unions of parametric
s("no inv distrib", Vector{Union{Int,String}} <: Union{Vector{Int},Vector{String}})
s("unionall union", (Ref{T} where T<:Union{Int,String}) <: Union{Ref{Int},Ref{String}})
# ambiguity & intersection
f(x::Vector{T}, y::T) where T<:AbstractString = 1
f(x::Vector{T}, y::T) where T<:Integer = 2
s("isect empty-elt", typeintersect(Tuple{Vector{T},T} where T<:AbstractString, Tuple{Vector{T},T} where T<:Integer))
using Test
g(x::Vector{<:AbstractString}) = 1
g(x::Vector{<:Integer}) = 2
s("Union{} vec ambiguous?", try g(Union{}[]) catch e typeof(e) end)
s("detect_amb", length(Test.detect_ambiguities(Main)))
s("ti noncommutative a", typeintersect(Tuple{T,Vector{T}} where T, Tuple{Union{Int,String},Vector}))
s("ti b", typeintersect(Tuple{Union{Int,String},Vector}, Tuple{T,Vector{T}} where T))
