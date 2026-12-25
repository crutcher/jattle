# `first` of a struct with no `iterate` (#2057): the error names `iterate`, which `first` calls.
struct N end
println(first(3))
println(first(N()))
