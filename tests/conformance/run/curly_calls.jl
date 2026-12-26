# Calls of a curly (#2089): `H{T…}(x…)` evaluates `Core.apply_type(H, T…)`, then calls the type it
# made, as Julia 1.14 lowers it. The builtin parametric types' constructors run: a tuple type's
# converts each element, a union's gives back a value it holds. The head and its parameters are read
# before the arguments. (The definition of `pair` gives the program its methods; with none, a type
# called is refused, #2435.)
pair(S) = Tuple{S, S}((1, 2.0))
println(pair(Float64))
println(pair(Int))
println(Tuple{Int, Float64}((1.0, 2)))
println(typeof(Tuple{Int, Float64}((1.0, 2))))
println(Tuple{}(()))
println(Tuple{Bool}((1,)))
println(Tuple{Integer, Real}((1, 2.0)))
println(Tuple{Union{Nothing, Int}, Any}((nothing, :x)))
println(Union{Int, Bool}(1))
println(repr(Union{Int8, Bool}(true)))
println(Union{Int}(2.0))
T = Tuple{Int, Int}
println(T((1.0, 2.0)))
println(Tuple{(print("head "); Int)}(((print("arg "); 3.0),)))
