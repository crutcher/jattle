# A chain's second operand runs before its first when it is compound; the rest run left to right,
# and stop at the first false.
x = begin print(1); 1 end < begin print(2); 2 end < begin print(3); 3 end
println()
println(x)
y = begin print(1); 5 end < begin print(2); 2 end < begin print(3); 3 end
println()
println(y)
