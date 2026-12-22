# Types are values (#655): a name gives the type, which prints as Julia shows it; `===` compares them,
# and a call with one dispatches on `Core.TypeEgal{T}`, which is under the type's kind.
x = Int
println(x)
println(Int === Int64, x === Int, Int === Integer)
println(Any, Float64, Bool, UInt, Integer, DataType)
println((Int, 1))
f(y) = y
println(f(Int))
h(t::DataType) = 1
h(t) = 2
println(h(Int), h(1))
