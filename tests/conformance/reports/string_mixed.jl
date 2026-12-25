# `"a" * 1` has no method (#1675, #1682): `*(::Any, ::Any, ::Any, ::Any...)` matches both arguments and
# is first; then methods that match the second, an `Int64` under `Real` and `Number`.
println(1)
println("a" * 1)
