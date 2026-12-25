# The integer types' constructors (#1645): `T(x)` of an integer or a `Bool` is its value in `T`, and of a
# character `T(codepoint(c))`; `codeunit(s, i)` is a `UInt8` and `codepoint(c)` a `UInt32` (#1582). A type's
# value calls its constructor.
println(UInt8(255), " ", Int8(-128), " ", UInt16(true), " ", Int16(0xff), " ", UInt32(-0 + 7), " ", Int32(0xffff))
println((UInt8(1), Int8(1), UInt16(1), Int16(1), UInt32(1), Int32(1), UInt64(1), Int128(1), UInt128(1)))
println(typeof(Int128(-1)), " ", UInt128(0xff) * 0x02, " ", Int8(-1) < UInt8(1), " ", Int16(-2) ÷ UInt8(3))
println(UInt64(9223372036854775807), " ", Int128(0xffffffffffffffffffffffffffffffff >> 1))
println(codeunit("héllo", 1), " ", codeunit("héllo", 2), " ", codeunit("héllo", 3), " ", (codeunit("ab", 2),))
println(codepoint('a'), " ", (codepoint('é'), codepoint('€')), " ", UInt32('b'), " ", UInt8('a'), " ", Int32('€'))
f = UInt8
println(f(7), " ", typeof(f(7)), " ", Int128(UInt8(200)) + 1)
println(Char(97 + Int8(1)), " ", Int8(-1) % UInt8(2), " ", -Int8(-128))
