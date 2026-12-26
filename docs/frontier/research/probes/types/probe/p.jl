println(VERSION)
ms=Base.morespecific
show_(s,x)=println(s," => ",x)
# diagonal and transitivity
show_("diag1", Tuple{Int,Int} <: Tuple{T,T} where T)
show_("diag2", Tuple{Int,String} <: Tuple{T,T} where T)
show_("diagNum", Tuple{Number,Number} <: Tuple{T,T} where T)
A=Tuple{Number,Number,Ref{Number}}; B=Tuple{T,T,Ref{T}} where T; C=Tuple{S,S,Ref{Q}} where Q where S
show_("paper trans", (A<:B, B<:C, A<:C))
show_("Ref Pair", Ref{Pair{T,T} where T} <: Ref)
# normalization / equality
show_("T where T", (T where T) === Any)
show_("where unused", (Int where T) === Int)
show_("Vector{T} where T==Vector", (Vector{T} where T) === Vector)
show_("alpha ===", (Vector{T} where T<:Real) === (Vector{S} where S<:Real))
show_("alpha ==", (Vector{T} where T<:Real) == (Vector{S} where S<:Real))
show_("order ===", (Dict{K,V} where K where V) === (Dict{K,V} where V where K))
show_("order ==", (Dict{K,V} where K where V) == (Dict{K,V} where V where K))
show_("distrib ==", Tuple{Union{Int,String}} == Union{Tuple{Int},Tuple{String}})
show_("== not ===", (Tuple{T} where T<:Real, Tuple{Real}, (Tuple{T} where T<:Real)==Tuple{Real}, (Tuple{T} where T<:Real)===Tuple{Real}))
show_("typeof Vector{Int}", (typeof(Vector{Int}), typeof(Vector), typeof(Tuple{T} where T), typeof(Ref{T} where T<:Int)))
# bounds
show_("Complex{String}", try Complex{String} catch e sprint(showerror,e) end)
struct S{T<:Integer} end
show_("S{String}", try S{String} catch e sprint(showerror,e) end)
show_("S where T<:Any vs S", (S{T} where T) == S)
show_("S{<:String}", try S{<:String} catch e sprint(showerror,e) end)
show_("S <: S{<:Integer}", S <: S{<:Integer})
# sparams
f(x::Vector{T}, y::T) where T = T
g(x::Union{Int,T}) where T = @isdefined(T) ? T : :undef
h(x::T, y::T) where T = T
k(::Type{Vector{T}}) where T = T
h2(x::Tuple{Vararg{T,N}}) where {T,N} = (T,N)
u(x::Vector{>:T}) where T = @isdefined(T) ? T : :undef
show_("g(1)", g(1)); show_("g(s)", g("s")); show_("h", h(1,2)); show_("h2 ()", try h2(()) catch e sprint(showerror,e) end)
show_("h2", h2((1,2))); show_("u", u(Int[1]))
# specificity
p1(a,b)=ms(a,b)
a=Tuple{Vararg{Integer}}; b=Tuple{Any}; c=Tuple{Any,Vararg{Int}}
show_("nontrans", (p1(a,b),p1(b,c),p1(a,c),p1(c,a)))
# cycle
x=Tuple{Type{T},Array{T}} where T<:Array
y=Tuple{Type,Array{T}} where T
# intersection approximations
show_("ti1", typeintersect(Tuple{T,T} where T, Tuple{Union{Int,String},Any}))
show_("ti2", typeintersect(Tuple{T,T} where T<:Number, Tuple{Int,Real}))
show_("ti3", typeintersect(Tuple{Vector{T},T} where T, Tuple{Vector,Int}))
show_("ti4", typeintersect(Tuple{T,Ref{T}} where T, Tuple{Any,Ref{<:Integer}}))
show_("ti5", typeintersect(Type{Int}, DataType))
show_("ti6", typeintersect(Val{T} where T<:AbstractString, Val{T} where T<:Integer))
show_("ti6b", typeintersect(Tuple{Array{T,1} where T<:AbstractString}, Tuple{Array{T,1} where T<:Integer}))
show_("vararg N", typeintersect(Tuple{Vararg{Int,N}} where N, Tuple{Any,Any}))
show_("NTuple", (NTuple{3,Int} === Tuple{Int,Int,Int}, Tuple{Vararg{Int,N}} where N))
