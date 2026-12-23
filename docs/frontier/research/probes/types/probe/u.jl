struct P{A,B} end
Neg(T) = Ref{>:T}
Kappa(T) = P{Y, <:Neg(Y)} where Y>:T
const Theta = P{Z, <:Neg(Kappa(Z))} where Z
r = try Kappa(Theta) <: Theta catch e typeof(e) end
println("Ghelli gadget => ", r)
# specificity involving static params
ms=Base.morespecific
println(ms(Tuple{Type{T},Vector{T}} where T, Tuple{Type,Any}))
# three method cycle from test/specificity.jl
a=Tuple{T,Vararg{T}} where T<:Integer; b=Tuple{Integer,Vararg{String}}; c=Tuple{Integer,Vararg{Union{Int,String}}}
println("cycle ", (ms(a,b),ms(b,c),ms(c,a)))
# intersection order / representation noncommutativity
x=Tuple{Vector{T},T} where T<:Real; y=Tuple{Vector{S},S} where S>:Int
println(typeintersect(x,y), " | ", typeintersect(y,x))
i=typeintersect(x,y); println((i<:x, i<:y))
# over-approximation witness search
import Random
atoms=Any[Int,String,Float64,Real,Integer,Number,Any,Union{Int,String}]
