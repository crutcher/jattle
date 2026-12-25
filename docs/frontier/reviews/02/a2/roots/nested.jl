# The only handle is in a tuple in an immutable instance, in a caller's slot.
mutable struct M
    x
end
struct P
    a
    b
end
callee() = (M(0); M(1); 3)
function caller()
    p = P(1, (2, (M(42), 5)))
    n = callee()
    p.b[2][1].x + n
end
println(caller())
