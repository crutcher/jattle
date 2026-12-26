# `Val{1}()` (#2089): the curly call lowers and runs, but Verne has no `Val`, Base's parametric
# struct `struct Val{x} end`, and no parametric structs yet.
# Lifted by: #1237
println(0)
v = Val{1}()
println(v)
