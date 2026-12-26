# `getglobal` of a name that isn't a `Symbol` (#2352): 1.14's `TypeError`.
println(getglobal(Main, :println) === println)
getglobal(Main, 1)
