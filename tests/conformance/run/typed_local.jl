# Typed locals (#2080): `local x::T = v`, and `x::T = v` in a local scope, convert on every assignment
# (`Base.convert`, then `Core.typeassert`), as 1.14 does. An assignment's value is its right side,
# unconverted, and the declaration covers the whole scope, assignments before it too.
function f1()
    local x::Int = 2.0
    x = 3.0
    x
end
println(f1(), " ", typeof(f1()))
function f2()
    y = (x::Float64 = 1)
    (x, y)
end
println(f2())
function f3()
    z = 1.0
    local z::Int
    z
end
println(f3(), " ", typeof(f3()))
function f4(b)
    if b
        local w::Float64 = 2
    else
        w = 3
    end
    w
end
println(f4(true), " ", f4(false))
function f5(a)
    a::Float64 = a
    a
end
println(f5(1))
function f6()
    local u::Union{Nothing, Float64} = nothing
    u = 1
    u
end
println(f6())
function f7()
    s::Int = 0
    for i in 1:3
        s = s + i / 1
    end
    s
end
println(f7(), " ", typeof(f7()))
function f9()
    local n::Int
    1
end
println(f9())
let
    local t::Float64 = 1
    println(t)
end
