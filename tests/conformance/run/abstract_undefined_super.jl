# An abstract type's supertype is read as a value (#740), so an unknown one is undefined.
abstract type Shape end
println(Shape)
abstract type Round <: Nope end
