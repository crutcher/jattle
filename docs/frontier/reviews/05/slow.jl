# How long `<:` takes on two shapes for which it has no limit (gives-up.md, section 3), and how long the model takes.
#   julia --startup-file=no slow.jl                              any version
#   julia -O1 --startup-file=no slow.jl model sig deep:7 ...     rc1: every pair of a universe, by rc1 and by the model
# The second shape stops at 32,767 unions on purpose: at one more the counter wraps (new-bugs.md, *counter*).
struct B{I,S} end
either(i) = Union{B{2i-1,Int},B{2i,Int}}
const RIGHT = Tuple{Vararg{B{I,T} where I}} where T
const LEFT = Ref{Any}(Int)
@noinline ask() = LEFT[] <: RIGHT       # through a Ref, or the compiler answers
function row(name, n, x)
    LEFT[] = x; ask()
    t = minimum(@elapsed(ask()) for _ in 1:5)
    println(rpad(name, 30), lpad(n, 6), "  ", rpad(ask(), 6), round(1000t; sigdigits = 2), " ms")
end
if isempty(ARGS)
    println(VERSION)
    foreach(n -> row("every choice is tried", n, Tuple{(either(i) for i in 1:n)...}), (8, 10, 12, 14, 16))
    foreach(n -> row("one pass, fails at the end", n, Tuple{(either(i) for i in 1:n)...,B{0,String}}), (8_000, 16_000, 32_000))
else
    include(joinpath(@__DIR__, "envtest.jl"))
    for u in ARGS[2:end]
        U = universe(u); msub(U[1], U[2]); U[1] <: U[2]
        rc1 = @elapsed a = [x <: y for x in U, y in U]
        model = @elapsed b = [msub(x, y) for x in U, y in U]
        println(rpad(u, 12), length(a), " pairs, ", count(a .!= b), " differ; rc1 ", round(rc1; sigdigits = 2), " s, the model ", round(model; sigdigits = 2), " s")
    end
end
