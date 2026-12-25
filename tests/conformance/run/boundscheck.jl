# `@boundscheck blk` (#2077): Julia's `if $(Expr(:boundscheck)) blk end`, whose block Verne always runs
# (the maintainer's answer B). Julia runs it too, except in code it inlines under a caller's `@inbounds`,
# where it may skip it; this program has no such call, so its output doesn't depend on inlining.
println(@boundscheck 3)
println(Base.@_boundscheck)

g(x) = (@boundscheck println("checked"); x)
println(g(1))

function h(v, i)
    @boundscheck (i < 1 || i > length(v)) && println("out of bounds: ", i)
    i <= length(v) ? v[i] : 0
end
println(h((1, 2, 3), 2))
println(h((1, 2, 3), 5))

k() = @boundscheck 7
println(k())
m() = Base.@_boundscheck
println(m())

q(x) = @boundscheck begin
    y = x + 1
    y * 2
end
println(q(1))

# Under a caller's `@inbounds`, a function Julia doesn't inline still runs its check.
@noinline nb(x) = (@boundscheck println("nb checked"); x)
f2() = @inbounds nb(5)
println(f2())

@boundscheck f3(x) = x + 1
println(f3(1))
