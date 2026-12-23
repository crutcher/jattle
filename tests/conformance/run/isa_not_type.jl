# `isa` with a non-type: Julia's TypeError (#740, #768).
println(isa(1, Int))
isa(1, 3)
