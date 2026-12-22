# A method's argument types are read as values (#655), so an unknown type is undefined.
f(x::Int) = x + 1
println(f(1))
g(x::Nope) = x
