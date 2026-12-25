# TypeEgal in error messages: which MethodError texts show Core.TypeEgal{T} (see ../typeegal.md).
cases = [
 "convert(Type{Int}, Float64)" => () -> convert(Type{Int}, Float64),
 "push!(Int[], Float64)" => () -> push!(Int[], Float64),
 "push!(Type{Int}[], Float64)" => () -> push!(Type{Int}[], Float64),
 "Int + Int" => () -> Int + Int,
 "sin(Int)" => () -> sin(Int),
 "Int(Float64)" => () -> Int(Float64),
 "x::Int = Float64" => () -> (local x::Int; x = Float64),
 "Vector{Int}([Float64])" => () -> Vector{Int}([Float64]),
 "setindex! Int[] Float64" => () -> (a = [1]; a[1] = Float64),
 "Float64 isa typeassert" => () -> Float64::Int,
 "f(::Type{Int}) given Float64" => () -> (f(::Type{Int}) = 1; f(Float64)),
]
for (k, f) in cases
    m = try f(); "no error" catch e; sprint(showerror, e) end
    lines = filter(l -> occursin("TypeEgal", l), split(m, '\n'))
    println(rpad(k, 30), isempty(lines) ? "clean: " * first(split(m, '\n')) : "TypeEgal: " * join(strip.(lines), " | "))
end
