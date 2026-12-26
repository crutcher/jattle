# A curly called with an element its tuple type cannot hold (#2089): the conversion's `InexactError`.
pair(S) = Tuple{S, S}((1, 2.0))
println(pair(Int))
Tuple{Bool}((2,))
