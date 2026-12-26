# `Set{Any}()` (#2089): the curly call lowers and runs, but Verne has no `Set` yet.
# Lifted by: #2049
println(0)
s = Set{Any}()
println(length(s))
