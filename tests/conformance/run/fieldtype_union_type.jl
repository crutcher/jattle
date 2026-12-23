# A part `Type{T}` of a union has no field, and leaves the others' (#836); a field none has is the first
# part's error.
struct P
    x::Int
end
println(fieldtype(Union{P, Type{Int}}, :x))
println(fieldtype(Union{P, Type{Int}}, 1))
println(fieldtype(Union{Type{Int}, Union{Tuple{Bool, Int}, Type{P}}}, 2))
println(fieldtype(Union{P, Type{Int}, Tuple{Bool}}, 1))
println(fieldtype(Tuple{Union{P, Type{Int}}}, 1))
println(fieldtype(Union{P, Type{Int}}, 2))
