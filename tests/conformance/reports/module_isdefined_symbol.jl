# `isdefined` of a module and a name that isn't a `Symbol` (#2352): 1.14's `TypeError`.
println(isdefined(Main, :Main))
isdefined(Main, 1)
