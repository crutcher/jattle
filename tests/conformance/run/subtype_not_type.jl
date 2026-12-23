# `<:` with a non-type, on either side: Julia's TypeError (#740, #768).
println(Int <: Any)
Int <: 3
