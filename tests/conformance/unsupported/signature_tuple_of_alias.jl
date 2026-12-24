# As `signature_tuple_of_type_alias`, `Type` being the one with another name (#764, #1004).
Q = Type
f(x) = 1
f(x::Tuple{Q{Bool}, Int}) = 2
println(f((Bool, 2)))
