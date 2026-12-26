# A parametric alias, `const A{T} = …` (#2373): 1.14 makes it `const A = (… where T)`, a `UnionAll`. Not
# supported yet.
# Lifted by: #2474
println(1)
const V{T} = Tuple{T}
println(V{Int})
