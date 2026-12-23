# Abstract types (#740): declared under `Any`, under one another and under a builtin abstract type;
# the same declaration again keeps the type, and a method dispatches on them.
abstract type Shape end
abstract type Round <: Shape end
abstract type Count <: Integer end
abstract type Shape end
println(Shape)
println(Round)
println(Count)
println(abstract type Unit end)
kind(x::Count) = 1
kind(x::Integer) = 2
kind(x::Union{Shape, Float64}) = 3
println(kind(5))
println(kind(true))
println(kind(2.5))
# Julia's error for a supertype that isn't abstract.
abstract type Bad <: Int end
println(0)
