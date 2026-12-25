S(x) = Symbol(x)
mutable struct Bx; v::Any; end
mutable struct Und; a::Int; b::Any; c::Union{Int,Nothing}; Und() = new(); end
struct U1; x::Union{Int8,Nothing}; y::Union{Float32,Int16,Missing}; end
mutable struct U2; x::Union{Int,Nothing,String}; end
struct Sq; n::Int; end
Base.iterate(s::Sq, i = 1) = i > s.n ? nothing : (i * i, i + 1)
Base.length(s::Sq) = s.n
@enum Fruit apple=1 banana pear=7
const G1 = Any[]
glob::Int = 3
function t001()
    l = Any[]
    for i in 1:3
        try
            try
                i == 2 && continue
                push!(l, i)
            finally
                push!(l, :f)
                i == 3 && break
            end
        finally
            push!(l, :g)
        end
    end
    Tuple(l)
end
function t002()
    l = Any[]
    f() = try
        return push!(l, 1)
    finally
        return push!(l, 2)
    end
    f()
    Tuple(l)
end
function t003()
    l = Any[]
    function f()
        for i in 1:3
            try
                error("a$i")
            catch e
                push!(l, S(e.msg))
                i == 2 && return length(current_exceptions())
            finally
                push!(l, length(current_exceptions()))
            end
        end
    end
    (f(), length(current_exceptions()), l...)
end
function t004()
    v = [1, 2, 3]; s = 0
    for x in v
        s += x
        length(v) < 6 && push!(v, x * 10)
    end
    (s, length(v), v...)
end
function t005()
    d = Dict(i => i for i in 1:5); n = 0
    for (k, v) in d
        n += 1
        isodd(k) && delete!(d, k)
    end
    (n, sort!(collect(keys(d)))...)
end
function t006()
    fs = Any[]
    for i in 1:3
        push!(fs, () -> (i += 1; i))
    end
    Tuple(f() + f() for f in fs)
end
function t007()
    x = 1
    f = () -> (x = x + 1)
    f(); f()
    g = let y = x; () -> (y += 1; x += y); end
    g(); (x, g(), x)
end
function t008()
    u = U1(nothing, Int16(3)); w = U1(Int8(1), missing)
    (u.x, u.y, w.x, w.y, u === U1(nothing, Int16(3)), u == w, sizeof(U1), isbitstype(U1))
end
function t009()
    a = U2(1); a.x = nothing; b = a.x; a.x = "z"
    r = try; a.x = 1.5; catch e; S(sprint(showerror, e)); end
    (b, S(a.x), r)
end
function t010()
    u = Und()
    r = try; u.b; catch e; S(sprint(showerror, e)); end
    (isdefined(u, :a), isdefined(u, :b), isdefined(u, :c), r)
end
t011() = S(repr("a\xff\u200b\U1f600\0\e\"\$\\é\u301"))
t012() = (S(repr('\ufffe')), S(repr('\xff')), S(repr('\u0301')), S(repr("\x7f")), S(repr('\'')))
t013() = map(S, (uppercase("straße ǆ ŉ"), lowercase("İΣ"), titlecase("ǆabc o'neil"), uppercasefirst("ǆa"), reverse("aé\u301z")))
t014() = (length("\xe2\x82"), length("a\xf0\x9f\x98b"), isvalid("\xed\xa0\x80"), collect("\xe2\x82x") |> length, textwidth("コa\u301😀"))
t015() = map(S, (string(1.0e-5), string(1f0 / 3), string(1e22), string(123456789.0), string(-0.0), string(5e-324), string(Float16(0.1))))
t016() = map(S, (repr([1.0 2.0; 3.5 4.25]), sprint(show, "text/plain", [1, 200, -3]), repr(Any[1, "a", :b, 'c', nothing, 1:2])))
t017() = map(S, (string(1 => 2 => 3), repr((a = 1, b = "x")), repr(Dict(:a => 1)), string((1,)), repr(1:2:9), repr(Set([1]))))
t018() = (kwf(; a, b = a + 1, c...) = (a, b, keys(c)); (kwf(a = 1), kwf(; b = 3, a = 2, z = 9, y = 8), try; kwf(b = 1); catch e; S(sprint(showerror, e)); end))
t019() = (l = Any[]; h(; x = push!(l, :x), y = push!(l, :y)) = 1; p(v, r) = (push!(l, v); r); h(; y = p(:b, 1)); h(x = p(:c, 1), y = p(:d, 2)); Tuple(l))
t020() = (map(S, (string(apple), repr(banana), string(Fruit(7)))), Int(pear), try; Fruit(3); catch e; S(sprint(showerror, e)); end, instances(Fruit))
@generated gen1(x...) = :(($(map(T -> QuoteNode(nameof(T)), x)...), length(x), $(length(x))))
@generated function gen2(x::T) where T
    T <: Integer ? :(x + 1) : T <: AbstractFloat ? :(x / 2) : :(error("no"))
end
t021() = (gen1(1, 2.0, "x"), gen1(), gen2(3), gen2(3.0))
t022() = (@eval w22() = 1; r = try; w22(); catch e; S(sprint(showerror, e)[1:40]); end; (r, invokelatest(w22)))
t023() = (r = Any[]; for i in 1:3; @eval w23() = $i; push!(r, invokelatest(w23)); end; Tuple(r))
t024() = (@eval const c24 = 5; @eval const c24 = 6; invokelatest(getglobal, @__MODULE__, :c24))
function t025()
    global glob = 4
    r = try; global glob = "x"; catch e; S(sprint(showerror, e)); end
    (glob, r)
end
t026() = (f(x::T...) where T = T; (f(1, 2), try; f(); catch e; S(sprint(showerror, e)); end))
function t027()
    i = 0
    @label a
    i += 1
    try
        i < 3 && @goto a
    catch
    end
    i
end
t028() = (x = Any[1, 2]; y = (x..., x...); push!(x, y); (length(x), y...))
t029() = (v = Union{Int,Missing}[1, missing, 3]; v[1] = missing; push!(v, 7); (sum(skipmissing(v)), count(ismissing, v), v...))
t030() = (v = Vector{Union{Nothing,Int8,Float64}}(undef, 3); fill!(v, nothing); v[2] = 1.5; v[3] = Int8(4); w = copy(v); v[1] = Int8(1); (w..., v...))
t031() = (s = Set{Any}([1, 1.0, 0x1, true, "a", :a]); (length(s), 1.0 in s, "a" in s))
t032() = (d = Dict{Any,Any}(NaN => 1, 0.0 => 2, -0.0 => 3); (d[NaN], d[0.0], d[-0.0], length(d)))
t033() = Tuple(keys(Dict(Symbol("k", i) => i for i in 1:12)))
t034() = Tuple(Set(string("s", i) |> S for i in 1:9))
t035() = (e = try; Dict(:a => 1)[:b]; catch x; x; end; (typeof(e), S(sprint(showerror, e))))
t036() = (e = try; (1, 2)[3]; catch x; x; end; S(sprint(showerror, e)))
t037() = map(f -> try; f(); catch e; S(sprint(showerror, e)); end, (() -> Int(1.5), () -> UInt8(300), () -> parse(Int, "x1"), () -> sqrt(-1.0), () -> [1, 2, 3][0:1], () -> "aé"[3], () -> factorial(21), () -> 1 ÷ 0))
t038() = map(f -> try; f(); catch e; S(sprint(showerror, e)); end, (() -> [1 2; 3 4] * [1, 2, 3], () -> reduce(+, Int[]), () -> zip(1:2, 1:3) |> collect |> length, () -> convert(Int, "a"), () -> Bx(), () -> (a = 1,).b))
t039() = (x = 0; f(n) = n == 0 ? x : (x += n; f(n - 1)); f(10))
t040() = (a = [3, 1, 2]; b = a; sort!(b); c = sort(a, rev = true); a[1] = 9; (b..., c..., a === b))
