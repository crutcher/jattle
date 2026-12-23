# `convert(Int, 2.5)` (#740): not a whole number, an `InexactError`.
println(convert(Int, 2.0))
convert(Int, 2.5)
