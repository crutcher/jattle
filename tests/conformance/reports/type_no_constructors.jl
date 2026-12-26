# `Any` has no constructors in Julia either (#1052), nor has a program's abstract type outside `Number`,
# also as a local's value; a number type has one, `convert` (`../run/constructor_builtin.jl`, #1104).
g(T) = T(1)
g(Any)
