# A curly called with no method definitions (#2435), with an element its tuple type cannot hold: the
# conversion's `InexactError`, as with them (`curly_call_inexact.jl`).
println(Tuple{Int}((1.0,)))
Tuple{Bool}((2,))
