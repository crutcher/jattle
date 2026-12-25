# `Int8(x)` of a `UInt8` past `typemax(Int8)` (#1645): `InexactError` from a type of the same width,
# named for `convert`, the value shown in hex.
println(Int8(0x7f))
println(Int8(0x80))
