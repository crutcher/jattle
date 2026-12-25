# The only handle is in a tuple in an immutable instance, which a caller holds.
mutable struct M
    x
end
struct P
    a
    b
end
callee() = (M(0); M(1); 3)
make() = P(1, (2, (M(42), 5)))
function caller()
    p = make()
    n = callee()
    p.b[2][1].x + n
end
println(caller())
