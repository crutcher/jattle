# Globals: set, read, set again, in the order of the statements.
a = 1
b = a + 1
a = b * 10
println(a, b)
c = (d = 3) + 1
println(c, d)
a = a + a; b = b + a
println(a, b)
