# Bit operations and shifts, by any count.
println(12 & 10, 12 | 10, 12 ⊻ 10, xor(12, 10))
println(~0, ~5)
println(1 << 3, 1 << 63, 1 << 64, 1 << -1)
println(-16 >> 2, -16 >>> 60, 16 >> 70, -16 >> 70)
println((12 & 10) & 8, |(1, 2, 4))
