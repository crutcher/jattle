# `a.x` is `Base.getproperty(a, :x)` (#826): a program's own `getproperty`, a new function of Main,
# doesn't capture it.
getproperty(a, b) = 42
struct P
    x
end
println(P(1).x)
println(getproperty(P(1), :x))
