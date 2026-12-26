# An inner constructor beside outer ones (#1700, #1056): an inner one calling the type, outer ones calling
# the inner, and a conversion that fails in `new`.
struct S
    x::Int
    S(a, b) = S(a * b)
    S(x) = new(x)
end
S(a, b, c) = S(a + b + c)
println(S(2, 3), " ", S(1, 2, 3))
struct T
    x::Float64
    y
    T(a) = new(a, a)
end
println(T(1), " ", typeof(T(1).y))
S(2.5)
