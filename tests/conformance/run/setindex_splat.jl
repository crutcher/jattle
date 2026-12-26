# Splatted indices, `a[i, s...] = v` and `a[s..., end] op= v` (#2090): with a splat, 1.14 binds each index
# that isn't a literal first, in order, names too, before `v`; `end` after a splat is
# `lastindex(a, (k - n) + length(s)…)`; the call is `Core._apply_iterate` of `setindex!`.
mutable struct Grid
    x::Int
end
function Base.getindex(g::Grid, i...)
    println("getindex ", i)
    g.x
end
function Base.setindex!(g::Grid, v, i...)
    println("setindex! ", v, " ", i)
    g.x = v
    g
end
Base.lastindex(g::Grid, d) = (println("lastindex ", d); 9)
p(s, v) = (println(s); v)
g = Grid(1)
s = (2, 3)
g[s...] = 4
g[p("i", 1), s...] = p("v", 5)
g[s..., end] = 6
g[p("s", s)..., end] = 7
g[1, s..., end, s..., end] = 8
r = (g[p("i", 1), s...] += p("v", 1))
println(r)
g[s..., end] -= 2
println(g)
f(g, t) = (g[t...] = 3; g[t..., 1] *= 2)
println(f(g, (4,)))
println(g)
