# `a[i, …] = v` and `a[i, …] op= v` (#2090, #2457) on a program's own type, whose `Base.setindex!`,
# `Base.getindex` and `Base.lastindex` print their arguments: so the order 1.14 reads the parts in,
# and the calls it makes, show. `v` is the value of the assignment. A tuple has no `setindex!`.
mutable struct Box
    x::Int
    y::Int
end
function Base.getindex(b::Box, i)
    println("getindex ", i)
    i == 1 ? b.x : b.y
end
function Base.setindex!(b::Box, v, i)
    println("setindex! ", v, " ", i)
    if i == 1
        b.x = v
    else
        b.y = v
    end
    b
end
function Base.setindex!(b::Box, v, i, j)
    println("setindex! ", v, " ", i, " ", j)
    b.x = v + i + j
    b
end
Base.lastindex(b::Box) = (println("lastindex"); 2)
p(s, v) = (println(s); v)
b = Box(1, 2)
r = (b[1] = 10)
println(r)
println(b)
b[p("i", 2)] = p("v", 20)
println(b)
b[p("i", 1), p("j", 2)] = p("v", 5)
println(b)
b[end] = 7
println(b)
r = (b[p("i", 2)] += p("v", 1))
println(r)
println(b)
b[end] -= 3
println(b)
f(b) = (b[2] = 40; b[1] *= 2)
println(f(b))
println(b)
g(b, i) = b[i] = i
println(g(b, 1))
println(b)
t = (1, 2)
t[1] = 3
