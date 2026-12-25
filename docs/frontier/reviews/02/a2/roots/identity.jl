# A handle is never given twice, and a moved cell is still itself.
mutable struct M
    x
end
function caller()
    M(0)
    a = M(1)
    M(0)
    b = M(1)
    M(0)
    a.x = 2
    (a === a, a === b, b.x, a.x, a, b)
end
println(caller())
