# `convert` to an integer type (#836, #1645): `Unsigned` and `Signed` of `x`'s width (`UInt64` of an
# `Int64`), and a concrete type by its constructor.
println(convert(Unsigned, 1))
println((convert(Unsigned, 1), convert(Signed, 0xff >> 1), convert(Unsigned, true), convert(UInt8, 3), convert(Int64, 0xff)))
println((convert(Integer, 0x01), convert(Float64, 0x02), convert(Bool, 0x01), convert(Int128, -1)))
