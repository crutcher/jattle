# `last` of a struct (#2057): the error names `lastindex`, which `last` calls.
struct N end
println(last(3))
println(last(N()))
