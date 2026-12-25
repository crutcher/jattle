# A program's abstract type under a builtin one that isn't a number (#1052).
abstract type Rule <: Function end
g(T) = T(1)
g(Rule)
