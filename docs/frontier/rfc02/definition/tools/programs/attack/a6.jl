S(x) = Symbol(x)
mutable struct At; @atomic n::Int; end
mutable struct Bx; v::Any; end
f6(x) = 1
f7(x::Int, y) = 1
f7(x, y::Int) = 2
t001() = startswith(String(gensym("")), "###")
t002() = (a = At(1); try; @atomic a.n += 0.5; catch e; S(sprint(showerror, e)); end)
t003() = time() > 0.0
t004() = (v = Union{Int,Missing}[1, missing, 3]; push!(v, 7); length(v))
t005() = (v = Union{Int,Missing}[1, missing, 3]; v[1] = missing; v[1] === missing)
t006() = (v = Vector{Union{Nothing,Float64}}(undef, 3); fill!(v, nothing); w = copy(v); w[2] === nothing)
t007() = (v = Union{Int,Nothing}[1, nothing]; append!(v, [3, nothing]); v[4] === nothing)
t008() = applicable(f7, 1, 2)
t009() = (a = Any[1, 2]; b = (a..., (a[1] = 5; a)...); b)
t010() = (v = Any[1, 2, 3]; g(x, y...) = (x, length(y)); g(v..., v...))
t011() = (d = IdDict{Any,Any}(1 => :a, 2 => :b, "x" => :c); (length(d), d[1], get(d, 3, :no), haskey(d, 2)))
t012() = hash(1.0) == hash(1), hash("abc") == hash(SubString("xabc", 2)), isequal(NaN, NaN), NaN == NaN, NaN === NaN, 0.0 === -0.0
t013() = S(string(Float32(1) / 3, ' ', 1e100, ' ', 1.0e-7, ' ', 100000.0, ' ', 1.0e6, ' ', 123456.789f0))
t014() = try; error("a", :b, 1); catch e; S(e.msg); end
t015() = (r = 1:0; (isempty(r), sum(r), collect(r) == Int[], length(5:-1:1), last(1:2:8), 3 in 1:2:9))
t016() = (x = 5; f = let x = x; y -> x + y; end; x = 10; g = y -> x + y; x = 20; (f(1), g(1)))
t017() = (s = 0; i = 1; while i <= 3; j = i; f = () -> (j += 1; j); s += f() + j; i += 1; end; s)
t018() = (a = [1, 2, 3]; it = Iterators.Stateful(a); popfirst!(it); push!(a, 9); collect(it) == [2, 3, 9])
t019() = (x = big(2)^70; S(string(x)))
t020() = (try; big"1" ÷ 0; catch e; typeof(e); end)
