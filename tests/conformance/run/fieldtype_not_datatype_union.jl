# `Type{T}` has no field in a union, whatever the others have (#836); a union of nothing else gives the
# first part's error.
println(fieldtype(Union{Tuple{Int}, Type{Int}}, 1))
println(fieldtype(Union{Type{Int}, Type{Bool}}, 1))
