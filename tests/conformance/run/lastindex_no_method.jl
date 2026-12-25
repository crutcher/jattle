# `x[end]` of a struct calls `lastindex`, which it lacks (#2057).
struct N end
println(3[end])
println(N()[end])
