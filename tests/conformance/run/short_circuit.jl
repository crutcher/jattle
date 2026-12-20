# && and || evaluate the right only when the left doesn't decide, and give it as it is.
println(true && false, false || true)
println(false && begin println(0); true end)
println(true || begin println(0); true end)
println(true && 5, false || nothing)
x = 1
true && (x = 2)
false || (x = x + 10)
println(x)
