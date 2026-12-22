# Functions (#656): definitions, the short form, recursion, `return`, a body's own locals,
# redefinition, and dispatch by type.
f(x) = x + 1
println(f(2))
function fact(n::Int)
    n <= 1 ? 1 : n * fact(n - 1)
end
println(fact(10))
fib(n) = n < 2 ? n : fib(n - 1) + fib(n - 2)
println(fib(15))
function h(x)
    if x > 0
        return 1
    end
    -1
end
println(h(5), h(-5))
z = 7
function k(y)
    z = y
    z
end
println(k(1), z)
m(x) = 1
m(x) = 2
println(m(0))
d(x::Int) = 1
d(x::Bool) = 2
println(d(true), d(5))
