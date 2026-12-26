# `-r` of a range is a `StepRange` (#2057). It was a `MethodError`.
# Lifted by: #2144
r = -(1:3)
println(first(r))
