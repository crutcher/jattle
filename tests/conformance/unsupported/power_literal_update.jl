# `x ^= -1` is a literal power (#940): `x` becomes 0.5.
# Lifted by: #940
x = 2
x ^= -1
println(x)
