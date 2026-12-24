# A curly inside a curly in a signature (#764), at any depth, and in a struct's field: the innermost type
# is made first.
f(x::Union{Int, Tuple{}}) = 1
f(x::Tuple{Union{Int, Bool}}) = 2
f(x::Tuple{Tuple{Int, Bool}, Union{Bool, Tuple{Int}}}) = 3
f(x) = 4
println(f(5), f(()), f((1,)), f((true,)), f(((1, true), false)), f(((1, true), (2,))))
println(f(((1, true), 2)), f(true), f((1, 2)))
g(x::Type{Tuple{Int, Bool}}, y::Int = 7) = y
g(x, y = 8) = y
println(g(Tuple{Int, Bool}), g(Tuple{Int}), g(Tuple{Int, Bool}, 1))
struct S
    a::Union{Int, Tuple{Bool}}
end
println(S(1), S((true,)), S(1).a)
