# Base's `(::Type{T})(x::T) where T<:Number` (#1104): a program's own number called with one of its
# values is that value, where the program has no method for it (`convert(T, x)` of a value that is a `T`).
struct Pair2 <: Number
    x::Int
    y::Int
end
println(Pair2(Pair2(1, 2)))
