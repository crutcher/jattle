# A tuple type's constructor, of an element its type can't hold (#2344): that element's conversion's
# `InexactError`, the first element's first.
g(T, x) = T(x)
println(g(Tuple{Int, Int}, (1.0, 2.0)))
g(Tuple{Int, Bool}, (1.5, 2))
