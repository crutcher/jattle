# RFC 05 review: the two representation-dependent answers, on any Julia version.
# Run with 1.12.6, 1.14.0-rc1 and a nightly; compare the lines.
ptr(x) = ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), x)
println("julia ", VERSION)

# 1. Pointer identity: the same query, with a lower bound that is `===` but a different object.
U1 = Union{Int,String}
x = Tuple{Union{Int,String}, Real}
S1 = TypeVar(:S, U1, Real);              y1 = UnionAll(S1, Tuple{S1,S1})
S2 = TypeVar(:S, x.parameters[1], Real); y2 = UnionAll(S2, Tuple{S2,S2})
println("identity: U1 === x.parameters[1] ", U1 === x.parameters[1],
        ", same object ", ptr(U1) == ptr(x.parameters[1]),
        "; x <: y1 ", x <: y1, ", x <: y2 ", x <: y2, ", y1 == y2 ", y1 == y2)

# 2. The meet node: a witness exists (S = Int), but is the UnionAll query true?
a = Tuple{Ref{W} where W>:Real, Int}
witness = Tuple{Ref{W} where W>:Int, Int}
q(ub) = (S = TypeVar(:S, Union{}, ub); W = TypeVar(:W, S, Any);
         UnionAll(S, Tuple{UnionAll(W, Ref{W}), S}))
println("meet: a <: witness ", a <: witness,
        "; a <: q(Union{Int,String}) ", a <: q(Union{Int,String}),
        ", a <: q(Real) ", a <: q(Real),
        ", a <: q(Union{Int,Float64}) ", a <: q(Union{Int,Float64}))
