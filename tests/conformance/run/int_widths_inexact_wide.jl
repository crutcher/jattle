# `Int64(x)` of an `Int128` out of `Int64`'s range (#1645): `InexactError`, named for `trunc`.
println(Int64(-9223372036854775808), " ", Bool(0x01))
println(Int64(-9223372036854775809))
