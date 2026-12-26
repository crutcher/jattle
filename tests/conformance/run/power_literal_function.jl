# In a function, a literal power is `Base.literal_pow`'s too (#940): `f(2)` is 0.5.
f(x) = x^-1
println(1)
println(f(2))
