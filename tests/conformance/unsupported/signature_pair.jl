# A signature's curly with any name as its head (#2088), nested: `Pair{Int, Bool}` inside a `Union`.
# Lowering reads each head; eval has no `Pair` yet.
# Lifted by: #2043
println(0)
g(x::Union{Nothing, Pair{Int, Bool}}) = 1
println(g(nothing))
