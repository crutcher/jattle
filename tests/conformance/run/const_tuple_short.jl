# `const a, b` from a tuple literal of fewer elements (#2373) is Julia's syntax error, as a
# destructuring's, after what runs before.
println(0)
const a, b = (1,)
