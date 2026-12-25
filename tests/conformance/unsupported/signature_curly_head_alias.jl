# A curly's head by another name, in a signature, with a type inside a tuple (#1004 and #1422 fixed the types; the alias is #1855).
# Lifted by: #1855
T = Tuple
Q = Type
f(x) = 1
f(x::T{Type{Bool}, Int}) = 2
f(x::Tuple{Q{Int}, Int}) = 3
println(f((Bool, 2)), f((Int, 2)))
