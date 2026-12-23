# Assigning a mutable struct's field needs mutable instances (#740, after layer 2c-2).
mutable struct M
    x
end
m = M(1)
println(m.x)
m.x = 2
println(m.x)
