# Integer literals of every width (#1645): hex, binary and octal ones are unsigned, sized by the digits
# written (octal by its value too, as JuliaSyntax's `parse_uint_literal`); a decimal one past `Int64` is an
# `Int128`. `print` writes each in decimal, and `show`, as in a tuple, an unsigned one in hex. `-0x01` is a
# call of `-`, at the literal's own type.
println(0xff)
println(0x0f, " ", 0x000f, " ", 0x0000000f)
println((0x01, 0x0002, 0x00000003, 0x0000000000000004, 0x00000000000000000000000000000005))
println((0b1, 0b000000001, 0o7, 0o777, 0o0000, 0o377))
println(typeof(0xff), " ", typeof(0x0100), " ", typeof(0x00000000), " ", typeof(0x1ffffffff), " ", typeof(0xffffffffffffffffffffffffffffffff))
println(9223372036854775808, " ", typeof(9223372036854775808))
println(-9223372036854775809, " ", typeof(-9223372036854775809), " ", typeof(-9223372036854775808))
println(170141183460469231731687303715884105727)
println((-170141183460469231731687303715884105728,))
println(0xffffffffffffffffffffffffffffffff)
println((0xffffffffffffffffffffffffffffffff, 0x1_0))
println(0x00 === 0x00, " ", 0x00 === 0x0000, " ", 0x01 === 1)
println(-0x01, " ", (-0x0001,), " ", typeof(-0x01))
