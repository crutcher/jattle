# A declared return type converts the value (#2085): `convert(Int, 2.5)` throws an `InexactError`.
f(x)::Int = x
println(f(2.0))
f(2.5)
