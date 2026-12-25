# A call whose callee is an expression (#1659): the callee is evaluated first, then the arguments,
# and its value is called, as Julia's lowering calls a statement's value.
println((x -> x - 1)(1))
println(((x, y) -> x * y)(3, 4))
k(a) = b -> b + 10
println(k(1)(5))
pair = (x -> x + 1, x -> x * 2)
println(pair[2](21))
println(pair[1](pair[2](3)))
make() = function (z)
    z * z
end
println(make()(7))
twice(f) = (f, f)
println(twice(x -> x + 3)[1](4))
println((false ? div : rem)(17, 5))
println((begin; -; end)(9, 4))
function picker(n)
    fs = (x -> x + 1, x -> x - 1)
    fs[2](n)
end
println(picker(10))
g = x -> y -> y * 2
println(g(0)(9))
nest() = () -> () -> 42
println(nest()()())
# The callee first (it prints -1), then the arguments (each prints itself), left to right.
function show_arg(v)
    println(v)
    v
end
function pick_fn()
    println(-1)
    x -> x * 100
end
println(pick_fn()(show_arg(1)))
println(((x, y) -> x - y)(show_arg(5), show_arg(2)))
