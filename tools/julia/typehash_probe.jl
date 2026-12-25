# The reference side of the type-hash oracle (#1610; RFC 08's probe). Prints each module's build id, then
# the reference's own `objectid` and `hash` of the types, instances and modules that
# `tools/typescript/src/typehash_model.ts` models, then the print order of four type- and struct-keyed `Dict`s.
# Run it in several processes:
#
#   tools/shell/julia_probe.sh tools/julia/typehash_probe.jl > run1.txt
#   bun tools/typescript/src/typehash_model.ts run1.txt run2.txt run3.txt
#
# The model reads only the `build_id` lines as input; every other line is what it is checked against.

struct P; x::Int; end
struct S end
struct R; a::Int; b::Float64; end
struct W; s::String; end
struct PP{T}; x::T; end
module A; struct P; x::Int; end; struct Q end; end

println("version ", VERSION)
for (name, m) in (("Core", Core), ("Base", Base), ("Base.Order", Base.Order), ("Main", Main), ("A", A))
    id = Base.module_build_id(m)       # (UInt128(hi) << 64) | lo, base/loading.jl:3274-3277
    println("build_id ", name, " ", repr(UInt64(id >> 64)), " ", repr(UInt64(id % UInt64)))
end

row(kind, label, v) = println(kind, " ", label, " objectid=", objectid(v), " hash=", hash(v))
for (label, T) in (
        ("Any", Any), ("Int64", Int64), ("Bool", Bool), ("UInt8", UInt8), ("String", String),
        ("Symbol", Symbol), ("Nothing", Nothing), ("Module", Module), ("DataType", DataType),
        ("Float64", Float64), ("Char", Char), ("Int8", Int8), ("Int128", Int128),
        ("Vector{Int64}", Vector{Int64}), ("Tuple{Int64,Int64}", Tuple{Int64,Int64}), ("Tuple{}", Tuple{}),
        ("Memory{UInt8}", Memory{UInt8}), ("Dict{Int64,Int64}", Dict{Int64,Int64}),
        ("Base.RefValue{Int64}", Base.RefValue{Int64}), ("IOBuffer", IOBuffer), ("Base.OneTo{Int64}", Base.OneTo{Int64}),
        ("Base.Order.ForwardOrdering", Base.Order.ForwardOrdering),
        ("Main.P", P), ("Main.S", S), ("Main.R", R), ("Main.W", W), ("Main.PP{Int64}", PP{Int64}),
        ("A.P", A.P), ("A.Q", A.Q))
    row("type", label, T)
    println("tnhash ", label, " ", reinterpret(UInt64, Base.typename(T).hash))
end
for (label, v) in (("Main.P(1)", P(1)), ("Main.P(-7)", P(-7)), ("Main.S()", S()), ("Main.R(1,2.5)", R(1, 2.5)),
                   ("Main.W(\"abc\")", W("abc")), ("Main.PP{Int64}(3)", PP{Int64}(3)),
                   ("A.P(1)", A.P(1)), ("A.Q()", A.Q()), ("Symbol(:abc)", :abc), ("String(\"abc\")", "abc"))
    row("inst", label, v)
end
for (label, m) in (("Core", Core), ("Base", Base), ("Main", Main), ("A", A))
    row("module", label, m)
end
println("dict types ", collect(keys(Dict(Int => 1, String => 2, Bool => 3, Float64 => 4))))
println("dict mixed ", collect(keys(Dict(S => 1, A.Q => 2, P => 3, Int => 4, A.P => 5))))
println("dict Main.P ", [k.x for k in keys(Dict(P(i) => i for i in 1:6))])
println("dict A.P ", [k.x for k in keys(Dict(A.P(i) => i for i in 1:6))])
