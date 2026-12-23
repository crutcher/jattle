# Assigning a mutable struct's field (#740; refused until mutable structs layer 2b).
mutable struct M
    x
end
m = M(1)
println(m.x)
m.x = 2
println(m.x)
