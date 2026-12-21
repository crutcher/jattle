# Ranges: printed, measured, indexed, iterated.
r = 2:5
println(r)
println(first(r), last(r), length(r), r[3])
println(5:4)
println(length(5:4), (1:0) == (7:6))
println(iterate(1:3), iterate(1:3, 3))
println(true:3)
