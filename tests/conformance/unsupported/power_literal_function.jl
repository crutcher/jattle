# In a function, only its call is refused (#940).
# Lifted by: #940
f(x) = x^-1
println(1)
println(f(2))
