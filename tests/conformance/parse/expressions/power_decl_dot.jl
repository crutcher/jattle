a ^ b
a ^ b ^ c
a^b^c^d
2^3
a^b * c
a * b^c
a^b.c
a.b^c
a[1]^2
f(x)^2
a^f(x)
a^-b^c
a::T
a::T::S
a::T + b
a + b::T
a^b::T
a::T^b
a.b::T
a::T.S
a::Union{T, S}
a::typeof(b)
a.b
a.b.c
a.b.c.d
a.b(c)
a.b[c]
a.b{T}
a.:b
a.:+
a.:(+)
a.(b)
a."b"
a.var"b"
a.b.c(d).e[f].g
A where T
A where {T}
A where {T, S}
A where T <: S
A where S <: T <: U
A where T where S
A{T} where T
A{T, S} where {T, S <: T}
Vector{T} where T <: Real
A where T + b
a::A where T
a...
