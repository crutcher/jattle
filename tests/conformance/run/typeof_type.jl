# A type's own type is its kind (#740): `DataType` for a declared type, `Any` and a tuple type, `Union`
# for a union, `TypeEq` for 1.14's `Type{T}`, `Core.TypeofBottom` for `Union{}`.
struct P
    x
end
abstract type A end
println(typeof(Int))
println(typeof(P))
println(typeof(A))
println(typeof(Any))
println(typeof(Tuple{Int, Bool}))
println(typeof(Union{Int, Bool}))
println(typeof(Type{Int}))
println(typeof(Union{}))
println(typeof(typeof(Int)))
println(typeof(Int) === DataType)
println(isa(P, DataType))
