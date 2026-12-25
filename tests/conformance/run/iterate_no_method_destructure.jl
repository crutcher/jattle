# Destructuring a struct with no `iterate` is a `MethodError` (#2057).
struct N end
a, b = N()
println(a)
