# `convert(Bool, 2)` (#740): only 0 and 1 are Bools, else an `InexactError`.
println(convert(Bool, 0))
convert(Bool, 2)
