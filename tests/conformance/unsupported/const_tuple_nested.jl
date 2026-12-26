# A nested pattern in a tuple `const` (#2373): not supported yet.
# Lifted by: #2474
println(1)
const a, (b, c) = 1, (2, 3)
println(a + b + c)
