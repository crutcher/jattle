# A struct's field that holds a tuple with a type in it (#1004).
struct S
    x::Tuple{DataType, Int}
end
println(S((Bool, 2)).x)
struct R
    x::Tuple{Type{Bool}, Int}
end
println(R)
