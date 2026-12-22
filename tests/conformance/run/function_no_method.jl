# A call with no method for its arguments' types is a `MethodError` (#656).
q(x::Int) = x + 1
println(q(1))
println(q(1.5))
