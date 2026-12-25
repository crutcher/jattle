# `isequal` of numbers isn't supported yet (#744 gave it strings and characters only; #1853).
# Lifted by: #1853
println(1)
println(isequal(1, 1.0))
