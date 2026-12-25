# Indexing a struct with no `getindex` is a `MethodError` (#2057): only a number indexes as itself.
struct N end
println(3[1])
println(N()[1])
