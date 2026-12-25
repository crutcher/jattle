# The only handle is in a waiting caller's statement value: `M(42)` is made before the other argument's call.
mutable struct M
    x
end
callee() = (M(0); M(1); 3)
second(m, n) = m.x + n
caller() = second(M(42), callee())
println(caller())
