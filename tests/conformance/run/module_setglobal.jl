# Assigning Main's globals through the module (#2352): `M.x = v` (`setproperty!`) and `setglobal!`, which
# give the value, the global taking it.
x = 1
d = 0
y = (Main.x = 2.5)
println(y, " ", x)
println(setglobal!(Main, :x, 3), " ", x)
Main.d = 4
println(d, " ", isconst(Main, :d))
f(v) = (Main.x = v)
println(f(7), " ", x, " ", getglobal(Main, :x))
g(v) = setglobal!(Main, :d, v)
println(g("s"), " ", d)
println(setproperty!(Main, :x, (1, 2)), " ", x)
