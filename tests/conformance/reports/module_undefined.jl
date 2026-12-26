# A name Main doesn't bind, read through the module (#2352): 1.14's `UndefVarError`.
x = 1
println(Main.x)
Main.zz
