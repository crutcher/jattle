# A method that two ambiguous ones beat is no candidate (#642).
f(a, b) = 0
f(a::Int, b) = 1
f(a, b::Int) = 2
f(a::Bool, b) = 4
f(1, 2)
