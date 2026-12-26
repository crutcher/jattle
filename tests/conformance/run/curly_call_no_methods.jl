# A curly called in a program with no method definitions (#2435): with no method bodies there is no
# dispatch, but a type is constructed as it is once a method is defined (`curly_calls.jl`): a tuple
# type converts each element, and a union gives back a value it holds.
println(0)
println(Tuple{Int}((1,)))
println(Union{Int, Bool}(1))
println(Tuple{Int, Float64}((1.0, 2)))
T = Tuple{Bool, Integer}
println(T((true, 1)))
println(Tuple{Bool}((1,)))
