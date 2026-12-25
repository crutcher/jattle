# Annotation macros (#2077): Base's hints to the compiler. A definition or an expression they annotate
# runs as it would without them, and a hint alone is `nothing` (the effects' `@_…_meta`s are `false`
# outside Base).
@inline f(x) = x + 1
println(f(2))

@noinline function g(x)
    2x
end
println(g(21))

Base.@propagate_inbounds h(x) = x * 3
println(h(2))

@inline Base.@propagate_inbounds k(x) = 5
println(k(0))

@inline function k2 end
k2(x) = 6
println(k2(0))

Base.@constprop :aggressive c(x) = x + 2
println(c(1))

Base.@assume_effects :total !:nothrow e(x) = x
println(e(4))

v = @inline w(x) = 9
println(v(0))

# On expressions: the expression's value.
println(@inline 3)
println(@inbounds (1, 2)[2])
@inbounds y = 5
println(y + 1)
println(Base.@assume_effects :foldable 1 + 2)

# Hints alone.
function m(x)
    @inline
    Base.@_propagate_inbounds_meta
    @nospecialize x
    x + 1
end
println(m(1))
q() = Base.@_foldable_meta
println(q())
println(@nospecialize)
println(Base.@constprop :none)

# Parameters.
p(@nospecialize(x), @nospecialize(y::Int), @specialize(z = 1)) = (x, y, z)
println(p(1, 2))
u(@nospecialize x) = x
println(u(4))
l = (@nospecialize(x), y) -> x + y
println(l(2, 1))

"A docstring on an annotated definition."
@inline f2(x) = 7
println(f2(0))
