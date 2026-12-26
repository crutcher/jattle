# `Base.f` reads Base's binding (#2064): a call through the path, the function as a value, a type, `nothing`,
# an operator's path, and a path inside a method.
println(Base.length((1, 2, 3)))
f = Base.length
println(f("abc"))
println(Base.length === length)
println(Base.Int64(2.0))
println(Base.nothing === nothing)
println(Base.:+(1, 2))
g(x) = Base.first(x)
println(g((5, 6)))
println(Base.iterate((7, 8), 2))
