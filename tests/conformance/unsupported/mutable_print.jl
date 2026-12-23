# Printing a mutable instance needs the heap, which print does not read yet (#740).
mutable struct M
    x
end
m = M(1)
println(m.x)
println(m)
