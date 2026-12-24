# A curly's head by another name, in a signature, with a type inside a tuple (#1004, #1422).
T = Tuple
Q = Type
f(x) = 1
f(x::T{Type{Bool}, Int}) = 2
f(x::Tuple{Q{Int}, Int}) = 3
println(f((Bool, 2)), f((Int, 2)))
