f()
f(a)
f(a, b)
f(a, b, c)
f(a, b,)
f(a; b)
f(a; b = 1)
f(a, b = 1)
f(a = 1, b = 2)
f(a = 1; b = 2)
f(; a)
f(; a = 1, b)
f(;)
f(a;)
f(a...)
f(a..., b)
f(a, b...; c...)
f(; a...)
f(a; b; c)
f(a)(b)
f(a)(b)(c)
f(g(a), h(b))
f(a + b, c * d)
f(a, (b, c))
f((a, b)...)
f(a = b = c)
f(:a => 1, :b => 2)
f(a,
  b)
f(
    a,
    b,
)
a.f(b)
a.b.f(c)
A.f(b; c = 1)
(f)(a)
(f + g)(a)
(a, b)(c)
+(a, b)
+(a, b, c)
(+)(a, b)
*(a)
==(a, b)
<(a, b)
f(+, a)
f(-)
f(::T)
f(x::T)
f(a)::T
A{T}
A{T, S}
A{T}(x)
A{<:T}
A{>:T}
A{T <: S}
A{T}{S}
A{}
A{T...}
f(x -> x, y)
f(a ? b : c)
f(a && b)
f(if a b else c end)
f(begin a end)
