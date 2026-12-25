# Closures printed (#1578): `print` writes a closure as its type name's singletonname (`#1`, `#outer##0`,
# a local function's own name), `show` (a tuple's elements) as its type and fields (`var"#1#2"()`), and
# `typeof` gives the type, named in `var"…"`.
f = x -> x + 1
println(f)
print(f); println()
println(typeof(f))
println((f,))
println((1, f))
g = function (a) a end
println(g)
println(typeof(g))
function outer(n)
    h = y -> y * 2
    h
end
k = outer(1)
println(k)
println(typeof(k))
println((k, 2))
let
    sq(z) = z * z
    println(sq)
    println(typeof(sq))
    println((sq,))
end
println(typeof(typeof(f)))
println(f isa Function)
println(typeof(f) <: Function)
s = (x -> x, y -> y)
println(s)
println(typeof(s))
