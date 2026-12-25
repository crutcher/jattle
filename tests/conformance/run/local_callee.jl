# A call through a local that holds a function (#745): a builtin, a program's function, a type.
let p = println
    p(2)
    p()
end
f(x) = x + 1
function g(y)
    h = f
    h(y)
end
println(g(2))
# A function passed as an argument, and one a call gives.
twice(h, x) = h(h(x))
pick(b) = b ? f : -
println(twice(f, 5), twice(-, 5))
let q = pick(true), r = pick(false)
    println(q(1), r(1), r(5, 3))
end
let T = Float64
    println(T(2))
end
# The callee is read before the arguments, so one that assigns it doesn't change what is called.
let h = f
    println(h((h = println; 5)))
    h(6)
end
swap(h) = h((h = println; 7))
println(swap(f))
# In a loop, each iteration's.
for op in (+, -, *)
    println(op(6, 2))
end
let s = 0, add = +
    while s < 3
        s = add(s, 1)
    end
    println(s)
end
