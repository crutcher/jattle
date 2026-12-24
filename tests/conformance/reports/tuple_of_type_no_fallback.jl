# #1422's second program (#1004): with no fallback, `(Bool, 2)` has no method, a `Tuple{DataType, Int64}`.
f(x::Tuple{Type{Bool}, Int}) = 1
println(f((Bool, 2)))
