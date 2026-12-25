# The only handle is in another cell, which was made first and set later.
mutable struct M
    x
end
callee() = (M(0); M(1); 3)
function fill(m)
    M(7)
    m.x = M((M(42), 1))
    0
end
function caller()
    m = M(0)
    fill(m)
    n = callee()
    m.x.x[1].x + n
end
println(caller())
