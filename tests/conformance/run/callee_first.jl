# Julia 1.14 reads a call's callee before its arguments (#667, 667c-2): an undefined callee throws
# before an argument prints.
println(1 + 2)
f(x) = x
println(f(print(1)))
nope(print(2))
