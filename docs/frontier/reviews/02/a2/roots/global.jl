# The only handle is in a global, read inside a call that made others.
mutable struct M
    x
end
g = M(42)
callee() = (M(0); M(1); 3)
function caller()
    n = callee()
    g.x + n
end
println(caller())
