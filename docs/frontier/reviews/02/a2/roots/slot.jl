# A waiting caller's slot holds the handle, and the statement that made the object has since made another. Lowering
# copies each value through a statement of its own, which holds it too: the slot alone is B1's driver's case.
mutable struct M
    x
end
callee() = (M(0); M(1); 3)
function caller()
    a = M(40)
    b = a
    i = 1
    while i < 4
        b = a
        a = M(40 + i)
        i = i + 1
    end
    n = callee()
    b.x + n
end
println(caller())
