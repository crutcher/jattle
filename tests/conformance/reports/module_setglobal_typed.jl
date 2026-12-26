# `setglobal!` of a typed global with a value of another type (#2352): no conversion, 1.14's `TypeError`.
global y::Int = 1
println(y)
setglobal!(Main, :y, 2.0)
