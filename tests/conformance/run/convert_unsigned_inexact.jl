# `convert(Unsigned, x)` of a negative `Int64` (#1645): `UInt64(x)`, whose `InexactError` is `convert`'s.
println(convert(Unsigned, 0))
println(convert(Unsigned, -1))
