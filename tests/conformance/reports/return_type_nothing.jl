# A bare `return` under a declared return type converts `nothing` (#2085): `convert(Float64, nothing)`
# has no method.
function g(x)::Float64
    x == 0 && return
    x
end
println(g(1))
g(0)
