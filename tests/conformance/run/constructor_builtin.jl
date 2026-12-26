# A builtin abstract number type called as a constructor (#1104), once a function is defined so that the
# call is dispatched (#1052): `T(x)` is `convert(T, x)`, as Julia's `convert(T, x::Number)` is `T(x)::T`.
f(x) = x
println(Integer(1))
println(Real(2.5), " ", Number(true), " ", Integer(true), " ", Signed(true), " ", Signed(false))
println(Integer(2.0), " ", Integer(-0.0), " ", Signed(3.0), " ", Real(-1))
println(AbstractFloat(3), " ", AbstractFloat(true), " ", AbstractFloat(-0.0), " ", Number(NaN))
println(repr(Unsigned(2)), " ", repr(Unsigned(true)), " ", repr(Signed(0x05)), " ", repr(Integer(Int8(-3))))
println(typeof(Integer(2.0)), " ", typeof(Signed(true)), " ", typeof(Integer(true)), " ", typeof(AbstractFloat(1)))
