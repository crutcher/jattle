# `UInt8(c)` of a character past `0xff` (#1645): `UInt8(codepoint(c))`, whose `InexactError` shows the
# code point as a `UInt32`.
println(UInt8('ÿ'))
println(UInt8('€'))
