# Mutable structs (#740, layer 2a): an instance is a cell in the heap, itself by its cell; its type,
# its supertypes, and a tuple holding it.
mutable struct M <: Integer
    x
end
a = M(1)
b = a
println(a === b)
println(M(1) === M(1))
println(typeof(a))
println(isa(a, M))
println(isa(a, Integer))
println(typeof(a) <: Real)
t = (M(2), 3)
println(t[2])
