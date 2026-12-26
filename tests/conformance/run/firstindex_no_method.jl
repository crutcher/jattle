# `x[begin]` of a symbol calls `firstindex`, which it lacks (#2057).
println(3[begin])
println(:s[begin])
