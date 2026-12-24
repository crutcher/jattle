# A method that fills defaults calls its own function, `#self#` (#745), not what its name means in its
# body: a parameter may have the function's name.
f(f, y = 2) = f + y
println(f(1), f(1, 5))
g(x, g = x + 1, z = g * 2) = x + g + z
println(g(1), g(1, 5), g(1, 5, 7))
h(a::Int, b = 1) = a + b
h(a::Bool, b = 2) = b
println(h(1), h(true), h(1, 3), h(false, 4))
