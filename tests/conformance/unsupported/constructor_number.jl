# Base has `(::Type{T})(x::T) where T<:Number`, which Verne lacks (#1104), so a program's own number is
# its own copy. Verne said that no method matches.
# Lifted by: #1104
struct Pair2 <: Number
    x::Int
    y::Int
end
println(Pair2(Pair2(1, 2)))
