# A lower bound in a signature type (#2088, layer 3): `Core.TypeVar(Symbol("#T1"), Int, Core.Any)`, the
# curly `Type{#T1}`, and `Core.UnionAll` around it, as 1.14 lowers `Type{>:Int}`. The method is defined
# (#1236), its signature open, `Tuple{typeof(g), Type{>:Int64}}`, but dispatch gives up on a type argument,
# `Core.TypeEgal{Integer}` against `Type{T}` (#1503), so the call is refused.
# Lifted by: #1503
println(0)
g(::Type{>:Int}) = 7
println(g(Integer))
println(g(Int))
