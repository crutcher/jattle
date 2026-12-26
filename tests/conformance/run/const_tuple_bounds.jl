# `const a, b = 1` (#2373): the second element is past the value's end, a `BoundsError` from
# `indexed_iterate`.
println(0)
const a, b = 1
