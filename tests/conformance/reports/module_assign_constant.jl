# A constant of Main, assigned through the module in a function (#2352): 1.14's constant's error.
const c = 1
f() = (Main.c = 2)
println(c)
f()
