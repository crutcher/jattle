# A field a struct has not (#836): a `BoundsError` that names no more of the type than `DataType`.
struct P
    x::Int
end
println(fieldtype(P, 1))
fieldtype(P, 2)
