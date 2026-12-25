# Which printed texts still show `Core.TypeEgal` (../typeegal.md): #776's and #916's fix prints `Type{T}` in
# signatures and in `convert`'s message. This sweeps what those don't reach: `Core.TypeEgal` as a type
# parameter, `@inferred`, `invoke`, and other places that print an argument's or a value's type.
# Each line: TypeEgal and the text around it, or clean and the first line. expected/typeegal_sweep.txt.
using Test
struct W{F}; f::F; end
f(::Type{T}, x::Int) where {T} = x
one1(::Type{Int}) = 1
unstable(::Type{T}) where {T} = Base.inferencebarrier(1)
amb(::Type{Int}, ::Any) = 1; amb(::Any, ::Type{Int}) = 2
kw(::Type{T}; a) where {T} = a
@noinline Base.@constprop :none thrower(::Type{T}, x) where {T} = error("no")
@noinline Base.@constprop :none thrower(g::Function, x) = (Base.donotdelete(g); error("no"))
err(g) = try g(); "no error" catch e; sprint(showerror, e) end
trace(g) = try g(); "no error" catch; join(string.(filter(fr -> fr.func === :thrower, stacktrace(catch_backtrace()))), "\n") end
cases = [
 "--- error messages of #776 and #916" => nothing,
 "f(Int, 1.5)" => () -> err(() -> f(Int, 1.5)),
 "push!(Int[], Float64)" => () -> err(() -> push!(Int[], Float64)),
 "amb(Int, Int)" => () -> err(() -> amb(Int, Int)),
 "kw(Int): a missing keyword" => () -> err(() -> kw(Int)),
 "kw(Int; b = 1): a wrong keyword" => () -> err(() -> kw(Int; b = 1)),
 "frame thrower(Int, 1)" => () -> trace(() -> thrower(Int, 1)),
 "--- TypeEgal as a type parameter" => nothing,
 "typeof(Int ∘ sin)" => () -> string(typeof(Int ∘ sin)),
 "repr(Int ∘ sin)" => () -> repr(Int ∘ sin),
 "(Int ∘ sin)(\"a\", 2)" => () -> err(() -> (Int ∘ sin)("a", 2)),
 "f(Int ∘ sin, 1)" => () -> err(() -> f(Int ∘ sin, 1)),
 "push!(Int[], Int ∘ sin)" => () -> err(() -> push!(Int[], Int ∘ sin)),
 "frame thrower(Int ∘ sin, 1)" => () -> trace(() -> thrower(Int ∘ sin, 1)),
 "frames of (Int ∘ sqrt)(-1.0)" => () -> (try (Int ∘ sqrt)(-1.0) catch; join(string.(filter(fr -> occursin("Composed", string(fr)), stacktrace(catch_backtrace()))), "\n") end),
 "Iterators.map(Int, 1:2) + 1" => () -> err(() -> Iterators.map(Int, 1:2) + 1),
 "splat(Int) + 1" => () -> err(() -> splat(Int) + 1),
 "typeof(Base.Fix1(Int, 1))" => () -> string(typeof(Base.Fix1(Int, 1))),
 "typeof(Returns(Int))" => () -> string(typeof(Returns(Int))),
 "typeof(W(Int))" => () -> string(typeof(W(Int))),
 "typeof(a closure over Int)" => () -> string(typeof(let T = Int; () -> T; end)),
 "typeof((Int(x) for x in 1:2))" => () -> string(typeof((Int(x) for x in 1:2))),
 "typeof(Broadcast.broadcasted(Int, [1]))" => () -> string(typeof(Broadcast.broadcasted(Int, [1]))),
 "--- @inferred and invoke" => nothing,
 "@inferred unstable(Int)" => () -> err(() -> @inferred(unstable(Int))),
 "@inferred identity(Int), Type{Int}" => () -> err(() -> @inferred(identity(Base.inferencebarrier(Int)))),
 "@inferred of a type or nothing" => () -> err(() -> (g = x -> Base.inferencebarrier(x) isa Int ? Int : nothing; @inferred(g(1)))),
 "invoke(one1, Tuple{Type{Float64}}, Float64)" => () -> err(() -> invoke(one1, Tuple{Type{Float64}}, Float64)),
 "invoke(one1, Tuple{Type{Int}}, Float64)" => () -> err(() -> invoke(one1, Tuple{Type{Int}}, Float64)),
 "invoke(sin, Tuple{Float64}, Int)" => () -> err(() -> invoke(sin, Tuple{Float64}, Int)),
 "invoke(f, Tuple{Type{Int}, Int}, Int, 1.0)" => () -> err(() -> invoke(f, Tuple{Type{Int}, Int}, Int, 1.0)),
 "invoke(one1, Tuple{Core.Typeof(Float64)}, Float64)" => () -> err(() -> invoke(one1, Tuple{Core.Typeof(Float64)}, Float64)),
 "invoke(one1, Tuple{Core.Typeof(Int)}, Float64)" => () -> err(() -> invoke(one1, Tuple{Core.Typeof(Int)}, Float64)),
 "invoke(METHOD, Float64)" => () -> err(() -> invoke(which(one1, (Type{Int},)), Float64)),
 "invoke(kw, Tuple{Type{Int}}, Int; b = 1)" => () -> err(() -> invoke(kw, Tuple{Type{Int}}, Int; b = 1)),
 "--- other messages that print a type of a type" => nothing,
 "Int::String" => () -> err(() -> Int::String),
 "local x::Int; x = Float64" => () -> err(() -> (local x::Int; x = Float64)),
 "Int.foo" => () -> err(() -> Int.foo),
 "Int()" => () -> err(() -> Int()),
 "Int[1](1)" => () -> err(() -> Int[1](1)),
 "for x in Int" => () -> err(() -> (for x in Int; end)),
 "length(Int)" => () -> err(() -> length(Int)),
 "Int[Int]" => () -> err(() -> Int[Int]),
 "if Int" => () -> err(() -> Int ? 1 : 2),
 "Vector{Int}(Int, 2)" => () -> err(() -> Vector{Int}(Int, 2)),
 "Dict{Int, Int}(Int => 1)" => () -> err(() -> Dict{Int, Int}(Int => 1)),
 "convert(Int, Union{})" => () -> err(() -> convert(Int, Union{})),
 "--- reflection" => nothing,
 "which(f, (Type{Int}, Int))" => () -> string(which(f, (Type{Int}, Int))),
 "which(f, (Type{Int}, Float64))" => () -> err(() -> which(f, (Type{Int}, Float64))),
 "Base.return_types(typeof, (Type{Int},))" => () -> string(Base.return_types(typeof, (Type{Int},))),
 "Base.infer_return_type(() -> Int)" => () -> string(Base.infer_return_type(() -> Int)),
 "the method instance of f(Int, 1)" => () -> (f(Int, 1); string(first(Base.specializations(which(f, (Type{Int}, Int)))))),
]
println("Julia ", VERSION)
for (k, g) in cases
    g === nothing && (println(k); continue)
    m = replace(Base.invokelatest(g), r"\n\s*(?=(to an object|Core\.TypeEgal|Type\{|Int64|S\{))" => " ")
    ls = filter(l -> occursin("TypeEgal", l), split(m, '\n'))
    t = isempty(ls) ? "clean     " * first(split(m, '\n')) : "TypeEgal  " * strip(first(ls)) * (length(ls) > 1 ? "  (+$(length(ls) - 1) lines)" : "")
    println(rpad(k, 52), first(replace(t, r" @ .*" => ""), 190))
end
