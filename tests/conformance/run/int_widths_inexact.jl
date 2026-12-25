# `Int64(x)` of a `UInt64` past `typemax(Int64)` (#1645): `InexactError`, named for `convert`.
println(Int64(0x7fffffffffffffff))
println(Int64(0xffffffffffffffff))
