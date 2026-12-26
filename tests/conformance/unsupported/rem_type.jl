# `x % T` converts by wrapping (#2057). It was a `MethodError`.
# Lifted by: #2144
println(300 % UInt8)
