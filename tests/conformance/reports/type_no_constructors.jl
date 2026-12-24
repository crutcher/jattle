# `Any` has no constructors in Julia either (#1052), nor has a program's abstract type, also as a local's
# value; a builtin that has some is refused (`../unsupported/constructor_builtin.jl`).
g(T) = T(1)
g(Any)
