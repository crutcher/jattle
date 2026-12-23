# A typed field of a mutable struct converts what it is given (#740, convert layer 3b): `m.x = 2.0`
# stores `2`. `setproperty!` gives the converted value, but the assignment's value is the right side.
mutable struct M
    x::Int
    f::Float64
    b::Bool
end
m = M(1, 2, true)
println(m)
m.x = 2.0
println(m)
println(setproperty!(m, :x, 3.0))
y = (m.x = 4.0)
println(y)
m.f = 7
m.b = 0
println(m)
println(m.x + 1)
