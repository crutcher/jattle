# A `MethodError` names a type argument by its lookup type, and one inside a tuple by its kind (#1004).
f(x::Int) = x
f(Int, (Int, 1), Union{}, ((Union{}, Union{Int, Bool}), Type{Int}))
