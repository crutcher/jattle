# A field no part of a union has (#836): the error is the first part's.
struct P
    x::Int
end
fieldtype(Union{P, Int, Nothing}, :z)
