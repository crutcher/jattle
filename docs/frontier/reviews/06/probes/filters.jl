# Filters whose predicate inference folds to `false` print Union{}[] (RFC 06, Proposal 3: folding decided by types).
println("if x: ", [x for x in Bool[] if x])
println("if !x: ", [x for x in Bool[] if !x])
println("if x < false: ", [x for x in Bool[] if x < false])
println("if false: ", [x for x in Float64[] if false])
println("if nothing == x: ", [x for x in Float64[] if nothing == x])
println("if (nothing == x) > 0: ", [x for x in Float64[] if (nothing == x) > 0])
println("if x > 5 (Int): ", [x for x in Int[] if x > 5])
g(x) = x < false
println("rt(<, Bool, false): ", Base._return_type(x -> x < false, Tuple{Bool}), " ", Base._return_type(x -> (nothing == x) > 0, Tuple{Float64}))
println("Iterators.filter rt: ", Base._return_type(Base._iterator_upper_bound, Tuple{typeof(Iterators.filter(x -> x < false, Bool[]))}))
