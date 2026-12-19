f() = 1
f(x) = x
f(x, y) = x + y
f(x::T) = x
f(::T) = 1
f(x = 1) = x
f(x, y = 1) = x
f(x...) = x
f(x; k) = k
f(x; k = 1) = k
f(; k...) = k
f(x)::T = x
f(x::S)::T = x
f(x::T) where T = x
f(x::T) where {T} = x
f(x::T) where {T <: S} = x
f(x::T, y::S) where {T, S} = x
f(x::T) where T where S = x
f(x::T)::T where T = x
(f::F)(x) = x
(::F)(x) = x
A.f(x) = x
A.B.f(x) = x
+(a, b) = a
a + b = c
a * b = c
a == b = c
a < b = c
-a = b
!a = b
Base.:+(a, b) = a
(+)(a, b) = a
f(x) = begin
    x
end
f(x) = (a; b)
f(x) = x -> x
f(x) = g(y) = 1
f(x) = y = 1
f(x) = x, y
f(x) = if x a else b end
f(x) =
    x
f(x) = x ? a : b
f(x) = return x
f((a, b)) = a
f(@nospecialize(x)) = x
A{T}(x) where T = new(x)
A{T}(x) = 1
f(x)(y) = 1
f(a.b) = 1
x.f = 1
f.(x) = 1
f(x)[1] = 1
$f(x) = x
f(x) += 1
f(x) .= 1
a ? f(x) = 1 : 2
