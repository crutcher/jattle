# An assignment to a typed local converts (#2080): `convert(Int, 2.5)` is an InexactError.
function f()
    local x::Int = 1
    println(x)
    x = 2.5
    x
end
f()
