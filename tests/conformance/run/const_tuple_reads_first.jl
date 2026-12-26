# `const a, b = 1, a + 1` (#2373): every element is evaluated before any name is declared, so `a` is
# not yet defined.
println(0)
const a, b = 1, a + 1
