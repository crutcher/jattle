# A range indexed by a float: Julia's ArgumentError (#2341).
r = 1:3
println(r[2])
println(r[2.0])
