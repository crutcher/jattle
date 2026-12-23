# A mutable struct's fields (#740, layer 2b): `m.x` reads its cell, `m.x = v` (`setproperty!`) writes it,
# and every reference sees the change.
mutable struct M
    x
    y
end
a = M(1, 2)
b = a
b.x = 3
println(a.x)
println(a === b)
a.y = a.x + 10
println(b.y)
println(setproperty!(a, :x, 7))
println(b.x)
println(setproperty!)
