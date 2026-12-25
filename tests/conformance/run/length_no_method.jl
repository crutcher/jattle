# `length` of a struct with no `length` is a `MethodError` (#2057): only a number is its own one element.
struct N end
println(length(3))
println(length(N()))
