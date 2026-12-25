function g(x)
    y = x + 1
    error("boom $y")
end
f(x) = g(x)
println("start")
f(1)
