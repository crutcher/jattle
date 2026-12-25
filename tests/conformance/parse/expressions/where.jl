Vector{T} where T
Array{T, N} where {T, N}
A{T} where T <: Real
A{T} where Int <: T <: Real
Dict{K, V} where V where K
f(x::T) where T = x
(Vector{T} where T)[]
