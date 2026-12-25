# The only handle is in a waiting caller's slot.
mutable struct M
    x
end
callee() = (M(0); M(1); 3)
function caller()
    m = M(42)
    n = callee()
    m.x + n
end
println(caller())
