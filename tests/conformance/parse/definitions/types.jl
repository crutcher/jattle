abstract type A end
abstract type A
end
abstract type A <: B end
abstract type A{T} end
abstract type A{T} <: B end
abstract type A{T} <: B{T} end
abstract type A{T <: S} <: B{T} end
abstract type A <: B.C end
abstract type A{T, S} <: B{T} end
abstract type
    A
end
abstract type A <: B{T} where T end
abstract type $A end
primitive type A 8 end
primitive type A 16
end
primitive type A <: B 32 end
primitive type A{T} 64 end
primitive type A{T} <: B{T} 128 end
primitive type A n end
primitive type A 8 * n end
primitive type A (8) end
primitive type A sizeof(B) end
primitive type $A 8 end
A <: B
A{T} <: B{T}
A >: B
T <: Union{A, B}
Union{}
Tuple{A, B}
Tuple{A, Vararg{B}}
NTuple{N, T} where {N, T}
Array{T, N} where {T <: Real, N}
Array{<:Real}
Array{>:Int}
Vector{Vector{T}} where T
Ref{T} where T >: Int
Val{1}
Val{:a}
Val{(1, 2)}
A{T; k}
A{T;}
typeof(x){T}
A.B{T}
A{T}.b
