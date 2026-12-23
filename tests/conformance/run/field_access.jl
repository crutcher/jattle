# A struct's fields by name (#740, layer 2c-2): `p.x` is `getproperty(p, :x)`, nested too, and
# `getproperty` is a function value.
struct P
    x
    y::Int
end
p = P(1.5, 2)
println(p.x)
println(p.y + 1)
struct R
    p
end
r = R(P(3, 4))
println(r.p.y)
println(getproperty(p, :y))
g = getproperty
println(g(p, :x))
println(getproperty)
struct Q
    a
end
println(Q((1, 2)).a)
