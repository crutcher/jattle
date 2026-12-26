# `isdefinedglobal` of a value that isn't a module (#2352): 1.14's `TypeError`, under `isdefined`'s name.
println(isdefinedglobal(Main, :Main))
isdefinedglobal(1, :x)
