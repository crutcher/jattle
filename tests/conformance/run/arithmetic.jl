# Int64 arithmetic, wrapping as Julia's does.
x = 9223372036854775807
println(x + 1)
println(-9223372036854775808 - 1)
println(3037000500 * 3037000500)
println(7 ÷ 2, -7 ÷ 2, 7 % -2, -7 % 2)
println(mod(-7, 2), mod(7, -2), fld(-7, 2), cld(-7, 2))
println(div(7, 2), rem(-7, 2))
println(+(1, 2, 3, 4), *(2, 3, 4))
println(-x)
