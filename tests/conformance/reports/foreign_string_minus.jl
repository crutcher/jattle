# `-` of two strings has no method, and no method of `-` takes a string (#1675): every candidate
# scores alike, so Julia lists the first three of the method table.
println(1)
println("a" - "b")
