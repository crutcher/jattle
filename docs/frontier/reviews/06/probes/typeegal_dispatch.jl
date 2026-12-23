# TypeEgal: which of 1.14's changes are dispatch and type-parameter design (see ../typeegal.md).
# Compare 1.13.5 with 1.14.0-rc1: Generator{I, Type{T}} matched Iterators.map(Int, 1:2) before 1.14.
g(::Base.Generator{I, Type{T}}) where {I, T} = "Type{$T}"
g(::Base.Generator) = "generic"
println("generator dispatch: ", g(Iterators.map(Int, 1:2)))
h(::Base.Splat{Type{T}}) where T = "Type{$T}"
h(::Base.Splat) = "generic"
println("splat dispatch: ", h(Base.splat(Pair)))
println("isa Type param: ", Iterators.map(Int, 1:2) isa Base.Generator{UnitRange{Int64}, Type{Int64}})
struct W{F}; f::F; end
println("W(Int): ", typeof(W(Int)))
k(::W{Type{T}}) where T = "Type{$T}"; k(::W) = "generic"
println("W dispatch: ", k(W(Int)))
println("Ref(Int): ", typeof(Ref(Int)), "  tuple: ", typeof((Int, 1)))
println("Some(Int): ", typeof(Some(Int)))
println("Fix1: ", typeof(Base.Fix1(convert, Int)))
println("closure: ", typeof(let T = Int; () -> T; end))
x = try convert(Type{Int}, Float64) catch e; sprint(showerror, e) end
println("convert msg: ", replace(x, '\n' => " | "))
println("Typeof: ", Core.Typeof(Int))
println("collect: ", eltype([T for T in (Int, Float64)]), " ", eltype(Any[Int][1:0]))
println("promote_op top: ", Base.promote_op(typeof, Int))
