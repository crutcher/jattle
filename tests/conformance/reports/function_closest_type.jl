# A type value against `Type{T}` (#642): Julia compares their parameters, `Type{!Matched{Int64}}`.
m(x::Type{Int}) = 1
m(x::Integer, y::Real) = 2
println(m(Int))
m(Float64, 2)
