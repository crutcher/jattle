# A curly's head by another name, in a signature (#1855, lifted by #2088): the head is read as a global,
# as 1.14 reads it, then `Core.apply_type` applied. A type inside a tuple too (#1004, #1422).
T = Tuple
Q = Type
U = Union
f(x) = 1
f(x::T{Type{Bool}, Int}) = 2
f(x::Tuple{Q{Int}, Int}) = 3
println(f((Bool, 2)), f((Int, 2)), f(1))
g(x::U{Int, T{Int, Bool}}) = 4
g(x) = 5
println(g(1), g((1, true)), g((1, 2)), g(true))
# Rebinding the alias later changes nothing: the signature took its value when the method was defined.
T = Union
println(f((Bool, 2)), g((1, true)))
h(x::T{Int, Bool}) = 6
h(x) = 7
println(h(1), h(true), h(2.5))
