# `Pair{Int, Float64}(1, 2)` (#2089): the curly call lowers and runs, but Verne has no `Pair` yet.
# Lifted by: #2043
println(0)
p = Pair{Int, Float64}(1, 2)
println(p)
