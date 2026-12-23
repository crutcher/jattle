# A MethodError's closest candidates name abstract types (#740).
abstract type Count <: Integer end
f(x::Count) = 1
f(x::Integer) = 2
println(f(3))
f(1.5)
