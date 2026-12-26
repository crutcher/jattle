# Inner constructors (#1700): short and long, with `new` converting each field to its type, in a mutable
# struct, with a default; a struct with any has no default constructors, so a call with its fields is a
# `MethodError`.
struct P
    x::Int
    P(x) = new(2x)
end
println(P(3), " ", P(2.5))
struct Q
    a
    b::Float64
    Q(a) = new(a, 1)
    function Q(a, b)
        new(a + b, b)
    end
end
println(Q(1), " ", Q(1, 2))
mutable struct M
    v::Int
    M() = new(7)
end
m = M(); m.v = 8; println(m)
struct D
    x
    D(x = 5) = new(x)
end
println(D(), D(1))
P(1, 2)
