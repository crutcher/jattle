# Float64 arithmetic: promotion of Int64 and Bool, `/`, exact comparisons, and Bool's strong zero.
# compare: paths merged float
println(1 + 1.5, 3 / 2, 1 / 0, -1 / 0, 0.0 / 0.0)
println(true + 0.5, false * -Inf, true * 2.5, 2.0 * 3)
println(-0.0 == 0.0, 0.0 === -0.0, 1 == 1.0, 9007199254740993 == 9007199254740992.0)
println(9007199254740993 > 9007199254740992.0, 1 < 1.5 < 2, NaN == NaN)
x = 0.1
y = x + 0.2
println(y, y == 0.3, y > 0.3)
println(-x, +x, 1e300 * 1e300, 5e-324 / 2)
