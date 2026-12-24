# As `signature_tuple_of_type`, by other names (#1004): for `Tuple`, for `Type`, and for a whole
# `Type{…}`.
T = Tuple
Q = Type
P = Type{Bool}
f(x) = 1
f(x::T{Type{Bool}, Int}) = 2
f(x::Tuple{Q{Int}, Int}) = 3
f(x::Tuple{Tuple{P}}) = 4
f(x::Union{Int, Tuple{Union{P, Bool}, Bool}}) = 5
println(f((Bool, 2)), f((Int, 2)), f(((Bool,),)), f((Bool, true)), f((true, true)))
