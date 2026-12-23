# A typed field given a value it would `convert` (#740): `m.x = 2.0` stores `2`, but the assignment's
# value is `2.0`, not `setproperty!`'s; that waits for lowering `a.x = v` itself (#826).
mutable struct M
    x::Int
end
m = M(1)
m.x = 2.0
println(m)
