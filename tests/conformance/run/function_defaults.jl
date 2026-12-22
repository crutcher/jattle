# Default arguments (#739): a method for each arity, the shorter ones filling the defaults in order (a
# later default sees an earlier one), typed or not.
f(x::Int, y = x + 1) = x * y
println(f(3), f(3, 5))
g(a, b = 1, c = b + 1) = a + 10 * b + 100 * c
println(g(1), g(1, 2), g(1, 2, 3))
function h(x, y::Int = 2)
    local t = x + y
    t
end
println(h(1), h(1, 5))
k(x = 7) = x
println(k(), k(true))
