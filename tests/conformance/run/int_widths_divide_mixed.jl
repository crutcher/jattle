# `/` of two integers converts each to a float at its own type (#2166), never at the promoted type, where
# a negative operand beside an unsigned one would wrap; `÷`, `%`, `mod`, `fld` and `cld` of the same pairs.
println(Int8(-70) / 0x02, " ", Int8(-70) / UInt8(186), " ", 0x06 / Int8(-2))
println(Int16(-2) / UInt16(2), " ", Int8(-2) / UInt16(2), " ", -1 / 0x02, " ", true / Int8(-1))
println(Int8(-70) ÷ 0x03, " ", Int8(-70) % 0x03, " ", mod(Int8(-70), 0x03), " ", fld(Int8(-70), 0x03), " ", cld(Int8(-70), 0x03))
println(0x46 ÷ Int8(-3), " ", 0x46 % Int8(-3), " ", mod(0x46, Int8(-3)), " ", fld(0x46, Int8(-3)), " ", cld(0x46, Int8(-3)))
println(typeof(Int8(-70) ÷ 0x03), " ", typeof(mod(Int8(-70), 0x03)), " ", typeof(Int8(1) / 0x02))
