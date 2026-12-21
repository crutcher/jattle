# A chain's operands run left to right, and stop at the first false: Julia 1.14's JuliaLowering
# (#366). 1.13's flisp ran a compound second operand first.
x = begin print(1); 1 end < begin print(2); 2 end < begin print(3); 3 end
println()
println(x)
y = begin print(1); 5 end < begin print(2); 2 end < begin print(3); 3 end
println()
println(y)
