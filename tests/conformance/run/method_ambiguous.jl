# A call that two methods apply to, neither more specific: Julia's ambiguity (#642).
f(x::Int, y) = 1
f(x, y::Int) = 2
println(f(1, 2.0))
f(1, 2)
