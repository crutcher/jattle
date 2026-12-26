# `do` blocks with no captures (#1660): `f(a) do x … end` is `f(x -> …, a)`, the block's closure passed
# first; with no parameters, with two, nested, and in a method's body.
f(g, a) = g(a)
println(f(2) do x
    x + 1
end)
h(g) = g()
println(h() do
    "no args"
end)
k(g, a, b) = g(a, b)
r = k(3, 4) do x, y
    x * y
end
println(r)
w(n) = f(n) do x
    x * 10
end
println(w(3))
println(f(1) do x
    f(x) do y
        y + 100
    end
end)
