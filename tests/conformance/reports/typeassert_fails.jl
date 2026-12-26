# A failed type assertion (#2080): `TypeError: in typeassert`, naming the type and the value's type.
f(v) = v::Int
println(f(1))
f(2.5)
