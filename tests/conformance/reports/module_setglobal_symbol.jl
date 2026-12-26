# `setglobal!` of a name that isn't a `Symbol` (#2352): 1.14's `TypeError`.
println(1)
setglobal!(Main, 1, 2)
