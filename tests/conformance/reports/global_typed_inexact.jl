# A typed global assigned a value that doesn't convert (#2351): `convert`'s `InexactError`, and the
# global keeps its value.
global y::Int = 1
println(y)
y = 2.5
