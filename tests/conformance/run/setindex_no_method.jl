# `a[i] = v` of a struct with no `setindex!` method (#2090): Base has none for it, so a `MethodError`
# naming the call, `v` first.
struct N end
println(1)
N()[2] = 3
