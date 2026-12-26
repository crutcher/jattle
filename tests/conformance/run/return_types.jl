# Declared return types (#2085): the body's value and each `return`'s converted to the type, which is
# evaluated once, in the body, before it runs; a function defined inside keeps its own returns. With
# defaults only the method with every parameter converts.
f(x)::Int = x
println(f(2.0))
println(typeof(f(Int8(3))))

function g(x)::Float64
    x > 0 && return x
    x + 1
end
println(g(3))
println(g(-3))

h(T)::T = 1
println(h(Float64), " ", h(Int8))

k()::(println("type first"); Int) = (println("body"); 1)
println(k())

function outer(x)::Float64
    inner(y) = return y
    println(typeof(inner(x)))
    inner(x)
end
println(outer(2))

function total(n)::Int
    s = 0.0
    for i in 1:n
        s += i
    end
    s
end
println(total(4))

d(x = 2.0)::Int = x
println(d(), " ", d(5.0))
