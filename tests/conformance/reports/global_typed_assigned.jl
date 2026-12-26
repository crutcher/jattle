# A global with a value given a type other than `Any` (#2351): 1.14's error.
y = 1
println(y)
global y::Int
