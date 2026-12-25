# Two cells that hold each other, one of them held; and a cycle that nothing holds.
mutable struct M
    x
    y
end
function callee()
    a = M(0, 0)
    b = M(a, 0)
    a.x = b
    3
end
function make()
    a = M(1, 0)
    a.y = M(42, a)
    a
end
function caller()
    a = make()
    n = callee()
    a.y.y.y.x + n
end
println(caller())
