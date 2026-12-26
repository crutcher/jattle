# Methods on `Type{P}` (#1700): a call method of the type itself, as `(::Type{P})(args…)`, with the
# callee named or not; one on an abstract type; and a call no method matches.
struct P
    x
end
(::Type{P})(a, b) = P(a + b)
(s::Type{P})(a, b, c) = s(a * b * c)
println(P(1, 2), " ", P(2, 3, 4), " ", P(7))
abstract type A end
struct B <: A
    v
end
(::Type{A})(x) = B(x)
println(A(1))
P(1, 2, 3, 4)
