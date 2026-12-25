# Indexing a string is by byte, giving a `Char` (#744, layer 3); M4 would index it as a scalar.
println("abc"[2])
