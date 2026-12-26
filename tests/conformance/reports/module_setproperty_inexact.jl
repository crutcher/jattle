# `M.x = v` of a typed global, where `v` doesn't convert (#2352): the conversion's `InexactError`, the
# global keeping its value.
global y::Int = 1
println(y)
Main.y = 2.5
