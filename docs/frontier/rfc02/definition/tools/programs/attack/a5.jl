S(x) = Symbol(x)
f4(x::Int) = 1
f4(x::String) = 2
f6(x) = 1
struct Pt; x::Int; y::Int; end
mutable struct Cn; const a::Int; b::Int; end
module Mo
export ex1
ex1(x) = x + 1
hid(x) = x * 2
const K = 5
v::Int = 3
end
using .Mo
t001() = applicable(f6, 1)
t002() = hasmethod(f4, Tuple{Int})
t003() = applicable(iterate, [1, 2])
t004() = applicable(length, 1:3)
t005() = (isdefined(Mo, :hid), isdefined(Mo, :nope), isdefined(Main, :Pt), Mo.K, ex1(2), Mo.hid(4), Base.isexported(Mo, :ex1), Base.isexported(Mo, :hid))
t006() = names(Mo) == [:Mo, :ex1]
t007() = (fieldnames(Pt), fieldtypes(Pt), nameof(Pt), parentmodule(Pt) === Main, ismutabletype(Cn), isconst(Cn, :a), isconst(Mo, :K))
t008() = map(f -> try; f(); catch e; S(sprint(showerror, e)); end, (() -> setfield!(Pt(1, 2), :x, 3), () -> (c = Cn(1, 2); c.a = 3), () -> (c = Cn(1, 2); c.b = "a"), () -> Pt(1, "a"), () -> Pt(1), () -> (if 1; 2; end), () -> ("a"::Int)))
t009() = map(f -> try; f(); catch e; S(sprint(showerror, e)); end, (() -> Pt(1, 2).z, () -> getfield(Pt(1, 2), 5), () -> Vector{Int}(undef, -1), () -> [1][2], () -> Vector{1, 2, 3}, () -> (1, 2)[0], () -> Mo.nope))
t010() = (a = Cn(1, 2); b = a; b.b = 7; c = Ref(a); c[].b += 1; (a.b, a === b, a == Cn(1, 8)))
t011() = (UInt(pointer(Vector{Float64}(undef, 4096))) % 64, UInt(pointer(Vector{UInt8}(undef, 3))) % 16)
t012() = Base.get_world_counter() > 5000
t013() = (S(string(x -> x)), S(string(typeof(x -> x))))
t014() = (sizeof("aé"), sizeof(Pt), Base.summarysize([1, 2, 3]), Base.summarysize("abc"), Base.summarysize((1, "a")))
t015() = (n = 0; f() = (n += 1; n < 3 ? f() : n); f())
t016() = (x = [1, 2, 3]; y = map(v -> (push!(x, v); v), copy(x)); (length(x), y...))
t017() = (a = 1:3; s = 0; for (i, x) in enumerate(a), y in zip(a, "abc"); s += i * x * y[1]; end; s)
t018() = (a = [1 2; 3 4]; b = a'; (b[1, 2], a * b == [5 11; 11 25], sum(a, dims = 1) |> vec |> Tuple, size(vcat(a, a)), a[:, 1] |> Tuple))
t019() = (a = zeros(Int, 2, 3); for I in CartesianIndices(a); a[I] = I[1] * 10 + I[2]; end; Tuple(a))
t020() = (a = [1.5, 2.5]; a .= a .* 2 .+ 1; b = a .> 5; (a..., b..., (a .^ 2)...))
