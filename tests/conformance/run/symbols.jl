# Symbol values (#740, layer 2c): `:x` literals, which `print` writes as `x` and a tuple or a struct
# shows as `:x`; `typeof`, `isa`, `===` and `==`.
println(:x)
println((:x, 1))
println((:a, (:b,)))
println(typeof(:x))
println(:x === :x)
println(:x === :y)
println(:x == :x)
s = :abc
println(s)
println(isa(s, Symbol))
println(Symbol <: Any)
struct P
    a
end
println(P(:q))
println(:hello, 1)
