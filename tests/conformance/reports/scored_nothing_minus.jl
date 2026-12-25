# `nothing - 1` has no method (#1682): the candidates that take the second argument, an `Int64`, come
# first.
println(1)
println(nothing - 1)
