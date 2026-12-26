# `Type{Int}` called (#2089): it has no constructor, and rc1's `MethodError` says the type exists.
f() = 0
println(Tuple{Int}((1,)))
Type{Int}(1)
