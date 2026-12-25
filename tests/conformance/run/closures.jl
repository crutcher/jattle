# Closures that capture nothing (#1578): anonymous functions, `function (x) … end`, a closure passed
# to a function, a local function in a `let`, closures in a method's body and in a closure's body.
f = x -> x + 1
println(f(2))
g = function (a, b)
    a * b
end
println(g(3, 4))
function apply(h, v)
    h(v)
end
println(apply(y -> y * 10, 5))
let
    sq(z) = z * z
    println(sq(7))
end
function outer(n)
    h = y -> y * 2
    h(n) + 1
end
println(outer(4))
k = x -> (inner = y -> y + 1; inner(x) * 2)
println(k(3))
typed = (x::Int, y::Int) -> x - y
println(typed(10, 3))
pair = (x -> x + 100, x -> x + 200)
second = pair[2]
println(second(1))
