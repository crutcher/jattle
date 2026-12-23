# A mutable instance that holds itself: Julia prints the cycle as `#= circular reference @-1 =#`,
# which isn't modelled yet (#740).
mutable struct M
    x
end
m = M(1)
m.x = m
println(m)
