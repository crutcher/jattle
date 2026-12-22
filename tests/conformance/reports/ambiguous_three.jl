# Three methods, none more specific than another: the candidates, the latest first, and the fix (#642).
p(a::Int, b, c) = 1
p(a, b::Int, c) = 2
p(a, b, c::Int) = 3
p(1, 2, 3)
