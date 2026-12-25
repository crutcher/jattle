S(x) = Symbol(x)
zz = 1
const zc = 5
mutable struct Bx; v::Any; end
struct Cf; k::Int; end
(c::Cf)(x) = c.k * x
struct Pr; d::Dict{Symbol,Any}; end
Base.getproperty(p::Pr, s::Symbol) = getfield(p, :d)[s]
Base.setproperty!(p::Pr, s::Symbol, v) = (getfield(p, :d)[s] = v)
Base.propertynames(p::Pr) = Tuple(sort!(collect(keys(getfield(p, :d)))))
t001() = invokelatest(isdefined, Main, :zc)
t002() = isdefined.(Ref(Main), [:zc, :zz, :zq]) == [true, true, false]
t003() = isdefined((Main, :zc)...)
t004() = fieldtype(Task, :donenotify)
t005() = (a = Any[1]; push!(a, a); b = deepcopy(a); (b[2] === b, b !== a, b[1]))
t006() = ("a\0b" < "a\0c", "a\0b" == "a\0c", cmp("a", "a\0"), :x < :y, "é" < "z", isless("", "a"))
t007() = (r = try; 1; catch; 2; else; 3; finally; 4; end; r)
t008() = (Cf(3)(4), map(Cf(2), (1, 2)), (Cf(2) ∘ Cf(3))(1), Base.Fix2(-, 1)(5))
t009() = (p = Pr(Dict(:a => 1)); p.b = 2; p.a += 5; (p.a, p.b, propertynames(p), hasproperty(p, :a)))
t010() = (2.1^3.3, exp(1.1), log(2.3), sin(1e6), tan(1.3), atan(1.0, 2.0), cbrt(2.1), hypot(3e200, 4e200))
t011() = (exp(1f0), log1p(1e-5), sinh(1.5), exp10(2.5), 2f0^0.5f0, cos(3.0f0), exp(-745.2), 10.0^-5)
t012() = map(x -> S(repr(tryparse(Float64, x))), ("1e400", "0x1.8p1", "infinity", "nan", " 1.5 ", "1_0", "1.5f0", "4.9e-324", "-0", ".5", "5."))
t013() = (parse(Float32, "16777217"), parse(Float32, "1.00000017881393432617187499"), parse(Int, "-0x1f"), parse(Int, "101", base = 2), tryparse(Int, "9223372036854775808"), parse(UInt8, "255"))
t014() = (typemin(Int128) ÷ 3, rem(typemin(Int128), 7), widemul(typemax(Int), 3), S(string(typemax(UInt128))), gcd(12, 18), powermod(3, 100, 7))
t015() = (round(2.5), round(Int, 3.5), round(-2.5), round(2.675, digits = 2), floor(Int, -1.5), trunc(1e20) == 1e20, round(1234.5, sigdigits = 2), ceil(Int8, 126.5))
t016() = (signbit(-NaN), signbit(copysign(NaN, -1.0)), isequal(-NaN, NaN), hash(-NaN) == hash(NaN), min(NaN, 1.0) === NaN, max(-0.0, 0.0) === 0.0)
t017() = (x = [3, 1, 2]; (sortperm(x) |> Tuple, partialsort(x, 2), searchsortedfirst([1, 3, 5], 4), sort(x, by = -) |> Tuple, issorted(x), argmax(x), extrema(x)))
t018() = (d = Dict("b" => 1, "a" => 2); (S(repr(sort(collect(d)))), S(string(d)), pop!(d, "a"), get!(() -> 9, d, "c"), length(merge(d, Dict("z" => 0)))))
t019() = (f(x::NTuple{N,T}) where {N,T} = (N, T); g(x::Vararg{Int,2}) = :two; g(x...) = :many; (f((1, 2)), f((1.0,)), g(1, 2), g(1), g()))
t020() = (io = IOBuffer(); print(io, "a", 1, 'c', :d, nothing, 1.5, [1]); seekstart(io); a = read(io, Char); b = readline(io); (a, S(b), eof(io)))
