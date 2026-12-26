# A typed global of Main assigned through the module (#2352): `M.x = v` and `setproperty!` convert to its
# type, as 1.14's `setproperty!` does, and `setglobal!` takes a value of the type; the global keeps it.
global y::Int = 1
v = (Main.y = 2.0)
println(v, " ", y)
println(setproperty!(Main, :y, 3.0), " ", y)
println(setglobal!(Main, :y, 4), " ", y)
global z::Float64
Main.z = 1
println(z)
f(a) = (Main.z = a)
println(f(5), " ", z)
g(a) = setproperty!(Main, :y, a)
println(g(6.0), " ", y, " ", typeof(y))
