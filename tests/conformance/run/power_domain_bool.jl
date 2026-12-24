# `false` to a negative power is a `DomainError` (#940), as 0 is.
n = -1
println(true^n)
println(false^n)
