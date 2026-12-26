# A curly called in a program with no method definitions (#2089): `Tuple{Int}((1,))` runs once any
# method is defined (`run/curly_calls.jl`), but with none, no type value is called.
# Lifted by: #2435
println(0)
println(Tuple{Int}((1,)))
println(Union{Int, Bool}(1))
