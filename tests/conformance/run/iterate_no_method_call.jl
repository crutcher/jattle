# `iterate` itself, of a struct and a state (#2057).
struct N end
println(iterate(3))
println(iterate(N(), 1))
