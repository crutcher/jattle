# A call with just the fixed arguments, the first wrong: the rest prints as `Int64...`, unmatched by
# nothing (#762).
h2(a::Int, rest::Int...) = 1
println(h2(1))
h2(1.5)
