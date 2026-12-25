# Arithmetic on integers of every width (#1645): an operation on two promotes them to the wider type, and at
# one width to the unsigned one, then wraps; a `Signed` and an `Unsigned` divide exactly, the result signed
# like the dividend (like the divisor for `mod`); comparisons are by value; a shift keeps the shifted type.
println(0xff + 0x01, " ", typeof(0xff + 0x01))
println(0xff + 1, " ", typeof(0xff + 1))
println((0x01 - 0x02, 0x0001 * 0x00ff, 0xf0 & 0x3c, 0xf0 | 0x0f, xor(0xff, 0x0f)))
println(9223372036854775808 + 0x01, " ", typeof(-9223372036854775809 * 0x0000000000000000000000000000000f))
println(-0x01, " ", ~0x00, " ", -0x0080 === 0xff80)
println(div(-7, 0x02), " ", rem(-7, 0x02), " ", fld(-7, 0x02), " ", cld(-7, 0x02), " ", mod(-7, 0x03))
println(typeof(div(-7, 0x02)), " ", typeof(mod(-7, 0x03)), " ", typeof(mod(0x07, -3)))
println(0x07 ÷ 0x02, " ", 0x07 % 0x02, " ", typeof(0x07 ÷ 0x02))
println(0xff < 1, " ", -1 < 0xff, " ", 0xff == 255, " ", 0xff != 255.0, " ", 0x01 <= true)
println(0x01 << 7, " ", 0x01 << 8, " ", 0x80 >> 7, " ", 0x80 >>> 1, " ", 0x01 << -1, " ", typeof(true << 0x01))
println(9223372036854775808 + 1, " ", typeof(9223372036854775807 + 9223372036854775808))
println(0xffffffffffffffffffffffffffffffff + 0x01, " ", -(-170141183460469231731687303715884105728))
println(0x07 / 0x02, " ", 0xff + 0.5, " ", 2.0 * 0x10, " ", 0x10 == 16.0)
println(Int64(0xff), " ", Bool(0x01), " ", Float64(0x0100), " ", Int64(0x7fffffffffffffff))
println(+0x05, " ", typeof(+0x05), " ", *(0x05), " ", typeof(-9223372036854775808))
