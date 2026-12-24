# As `signature_tuple_of_type`, with curlies between (#764, #1004).
f(x) = 1
f(x::Union{Int, Tuple{Union{Type{Bool}, Bool}, Int}}) = 2
println(f((Bool, 2)))
