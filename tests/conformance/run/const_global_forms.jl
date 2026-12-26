# `global const` and `const global` (#2373): the name declared global, then constant, as 1.14 lowers
# both; in a `let` too, where `global` makes the name the module's.
global const a = 1
println(a)
const global b = a + 1
println(b)
let
    global const c = b * 3
    println(c)
end
println(c)
global const d::Float64 = 2
println(d)
f() = a + b + c
println(f())
