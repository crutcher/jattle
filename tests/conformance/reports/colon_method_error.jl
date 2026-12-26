# A MethodError names `:`'s type `Colon`, as Julia does, not `typeof(Colon())` (#2556).
f(x::Int) = 1
println(typeof(:))
f(:)
