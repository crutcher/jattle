# Between top-level statements: what a statement leaves behind, and what only it held.
mutable struct M
    x
end
M(1)
g = M(M(42))
M(2)
g = g.x
M(3)
println(g.x)
println(g)
