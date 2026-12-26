# A typed global (#2351): `global x::T` and `x::T = v` give `x` a type; each assignment converts its value
# to the type, and the assignment's own value is the value assigned.
global y::Int
y = 2.0
println(y, typeof(y))
y = 3
println(y)
x = (y = 4.0)
println(x, " ", y)
z::Float64 = 1
println(z, typeof(z))
global w::Number = 2
w = 2.5
println(w)
a = 1
global a::Any
println(a)
global y::Int
println(y)
global u::Union{Nothing, Int} = 2.0
println(u)
let
    global v::Int = 7.0
end
println(v, typeof(v))
