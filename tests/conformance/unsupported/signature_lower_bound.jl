# A lower bound in a signature type (#2088, layer 3): `Core.TypeVar(Symbol("#T1"), Int, Core.Any)`, the
# curly `Type{#T1}`, and `Core.UnionAll` around it, as 1.14 lowers `Type{>:Int}`; Verne has neither a
# variable's lower bound nor `UnionAll` values yet.
# Lifted by: #1236
println(0)
g(::Type{>:Int}) = 7
println(g(Integer))
println(g(Int))
