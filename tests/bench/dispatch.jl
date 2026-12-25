# Calls that choose among four methods by their argument's type: 90,000 of them.
g(x::Int) = x + 1
g(x::Float64) = 2
g(x::Bool) = 3
g(x::Tuple) = 4
function f(n)
    s = 0
    i = 0
    while i < n
        i += 1
        s += g(i) + g(1.5) + g(true)
    end
    s
end
println(f(30000))
