# `setglobal!` of two arguments (#2352): 1.14's `ArgumentError`.
println(1)
setglobal!(Main, :x)
