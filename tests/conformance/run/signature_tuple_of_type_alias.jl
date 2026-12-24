# As `signature_tuple_of_type`, with a whole `Type{…}` by another name (#1004). A curly's head by another
# name (`T = Tuple`, `T{…}`) isn't supported: `unsupported/signature_curly_head_alias.jl`.
P = Type{Bool}
f(x) = 1
f(x::Tuple{Tuple{P}}) = 4
f(x::Union{Int, Tuple{Union{P, Bool}, Bool}}) = 5
println(f(((Bool,),)), f((Bool, true)), f((true, true)))
