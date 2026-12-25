struct Pt; x::Int; y::Int; end
struct Hs; s::String; n::Union{Int,Nothing}; end
mutable struct L2; a; b; L2() = (x = new(1); try; x.b; catch; x.b = 2; end; x); end
mutable struct Fl; x::Float64; u::Union{Int8,Nothing}; end
st(x::Union{T,Nothing}) where T = @isdefined(T)
tv(x::T, y::Vector{S}) where {T,S<:T} = (T, S)
da(a, b = a + 1, c = a * b) = (a, b, c)
kk(; a = 1, b = 2) = (a, b)
ty(::Type{T}, x::T = one(T)) where T = x
withres(f) = (l = Any[]; try; f(l); catch e; push!(l, e); finally; push!(l, :closed); end; Tuple(l))
t001() = (("a", 1) === (string("a"), 1), objectid(("a", 1)) == objectid((string("a"), 1)), Hs("a", 1) === Hs(string("a"), 1), Hs("a", nothing) === Hs("a", 0))
t002() = (try; (() -> try; return 1; finally; error("x"); end)(); catch e; e isa ErrorException; end, (() -> try; error("x"); catch; return 2; finally; 3; end)())
t003() = (x::Int = 1; g = () -> (x = 2.0); r = g(); (x, r, typeof(x)))
t004() = (x::Int = 1; g = () -> (x = 2.5); try; g(); catch e; (e isa InexactError, x); end)
t005() = (g = () -> zz5; if g === nothing; zz5 = 1; end; try; g(); catch e; (e.var, e.scope); end)
t006() = (da(1), da(1, 5), da(1, 5, 0), kk(; (a = 5, b = 6)..., a = 7), kk(; Dict(:b => 9)...))
t007() = (try; kk(z = 1); catch e; typeof(e); end, st(1), st(nothing), tv(1, Int[]), ty(Int), ty(Float64, 2.0))
t008() = begin; a, b... = (1, 2, 3); (; x, y) = Pt(4, 5); v = [1, 2]; v[1], v[2] = v[2], v[1]; (a, b, x, y, v...); end
t009() = (fs = [() -> i for i in 1:3]; s = 0; for i in 1:3; i = 10i; s += i; end; (map(f -> f(), fs)..., s))
t010() = (withres(l -> push!(l, 1)), withres(l -> throw(2)), L2().b)
t011() = (f = Fl(1, 3); f.x = 2; f.u = nothing; r = f.u; f.u = 4; (f.x, r, f.u, typeof(f.u)))
t012() = (n = 0; g() = (n += 1; n); r = 0 < g() < 5; q = (g() > 100 && g() > 0); (r, q, n))
t013() = (h(x::T) where T = (y -> (T, y))(1); h(2.0))
t014() = (a = (1, [2]); b = a; b[2][1] = 5; c = Base.setindex(a, 9, 1); (a[2][1], c[1], c[2] === a[2], a[1]))
t015() = (l = Any[]; for i in 1:3; for j in 1:3; j == 2 && continue; i == 2 && @goto out; push!(l, (i, j)); end; end; @label out; Tuple(l))
t016() = (r = try; :a; catch; :b; else; :c; finally; :d; end; s = try; error(); catch; :b; else; :c; end; (r, s))
t017() = (outer = 0; f() = (for i in 1:3; try; i == 2 && throw(i); outer += i; catch e; outer += 10e; continue; finally; outer += 100; end; end; outer); (f(), outer))
t018() = (d = IdDict{Any,Any}("a" => 1, Pt(1, 2) => 2, 1.0 => 3); (d[string("a")], d[Pt(1, 2)], get(d, 1, 0), length(d)))
t019() = (v = Any[]; x = Fl(1, nothing); finalizer(y -> push!(v, y.x), x); x.x = 7; finalize(x); r = isempty(v); (r, v[1]))
pk(x...; k...) = (length(x), length(k))
t020() = (pk(), pk(1, 2; a = 1), pk((1, 2)...; (b = 2, c = 3)...))
