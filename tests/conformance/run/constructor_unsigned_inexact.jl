# `Unsigned(x)` of a negative integer (#1104): `convert(UInt64, x)`'s `InexactError`.
f(x) = x
println(repr(Unsigned(7)))
Unsigned(-1)
