# A tuple type called as a constructor, as the type a local's value: Base's `(::Type{T})(x::Tuple) where
# T<:Tuple` converts each element, which Verne lacks.
# Lifted by: #2344
g(T, x) = T(x)
println(g(Tuple{Int}, (1,)))
