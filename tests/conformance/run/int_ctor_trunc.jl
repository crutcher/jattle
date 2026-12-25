# `UInt8(x)` of an `Int64` out of range (#1645): `InexactError`, named for `trunc`.
println(UInt8(200))
println(UInt8(256))
