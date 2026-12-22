# Calls through values (#667, 667c-1): types that convert, `Colon()`, and an unknown name's error.
println(Int(2.0), Float64(3), Bool(0), Int64(7.0))
c = (:)
println(c)
println(c(1, 3))
println(1:3)
F = Float64
println(F(2))
x = nope(1)
