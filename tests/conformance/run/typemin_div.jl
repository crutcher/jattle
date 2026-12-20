# typemin ÷ -1 has no Int64 quotient: div throws, rem gives 0.
x = -9223372036854775808
println(rem(x, -1))
println(mod(x, -1))
println(div(x, -1))
