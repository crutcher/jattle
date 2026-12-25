# `r[]` is the only element of a range of one (#2057); of any other, a `BoundsError`.
r = 3:3
println(r[])
println((1:2)[])
