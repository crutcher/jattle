# Does rc1's `<:` depend on which Union object (pointer) a query is built from? (RFC 05 review)
ptr(x) = ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), x)
U1 = Union{Int,String}
U2 = Union{Int,String}
println("two spellings of Union{Int,String}: === ", U1 === U2, ", same pointer ", ptr(U1) == ptr(U2))
S1 = TypeVar(:S, U1, Real); y1 = UnionAll(S1, Tuple{S1,S1})
x = Tuple{Union{Int,String}, Real}
println("x's first parameter is U1's object: ", ptr(x.parameters[1]) == ptr(U1))
println("x <: y1 (lb is U1's object): ", x <: y1)
# Same query with the lower bound taken from inside x, so `bb->lb == a` holds by pointer.
S2 = TypeVar(:S, x.parameters[1], Real); y2 = UnionAll(S2, Tuple{S2,S2})
println("x <: y2 (lb is x's own object): ", x <: y2, "   y1 == y2: ", y1 == y2)
# And in the other order: built from the same object throughout.
V = Union{Int8,String}
S3 = TypeVar(:S, V, Real); y3 = UnionAll(S3, Tuple{S3,S3})
println("Tuple{V,Real} <: y3, V shared: ", Tuple{V,Real} <: y3)
