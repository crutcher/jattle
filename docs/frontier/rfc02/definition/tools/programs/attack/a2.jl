S(x) = Symbol(x)
mutable struct Bx; v::Any; end
f2(x::Int, y) = 1
f2(x, y::Int) = 2
f3(x::Int) = :int
f3(x) = :any
f4(x::Int) = 1
f4(x::String) = 2
f5(x::T, y::T) where T<:Real = :same
f5(x::Real, y::Real) = :diff
struct Pt; x::Int; y::Int; end
Base.show(io::IO, p::Pt) = print(io, "<", p.x, ",", p.y, ">")
Base.:+(a::Pt, b::Pt) = Pt(a.x + b.x, a.y + b.y)
struct Wr{T}; v::T; end
abstract type Sh end
struct Ci <: Sh; r::Float64; end
struct Re <: Sh; w::Float64; h::Float64; end
area(c::Ci) = 3 * c.r^2
area(r::Re) = r.w * r.h
t001() = f2(1, 2)
t002() = try; f2(1, 2); catch e; S(first(split(sprint(showerror, e), '\n'))); end
t003() = (hasmethod(f3, (Int,)), hasmethod(f4, (Float64,)), hasmethod(f4, (Int,)), applicable(f4, "a"), applicable(f4, :a))
t004() = (length(methods(f3)), length(methods(f4)), length(methods(f5)))
t005() = try; f4(:a); catch e; S(first(split(sprint(showerror, e), '\n'))); end
t006() = which(f3, (Int,)) === which(f3, (String,))
t007() = (f5(1, 2), f5(1, 2.0), invoke(f3, Tuple{Any}, 1))
t008() = (string(Pt(1, 2)), sprint(show, [Pt(1, 2)]), sprint(show, Wr(Pt(3, 4)))) .|> S
t009() = (sum([Pt(1, 2), Pt(3, 4)]) === Pt(4, 6), Pt(1, 2) == Pt(1, 2), hash(Pt(1, 2)) == hash(Pt(1, 2)))
t010() = sum(area, Sh[Ci(1.0), Re(2.0, 3.0)])
t011() = S(sprint(showerror, try; [1, 2, 3][5]; catch e; e; end))
t012() = (x = Any[]; try; foreach(i -> (i == 3 && throw(i); push!(x, i)), 1:5); catch e; push!(x, (:c, e)); end; Tuple(x))
t013() = (a = [1, 2, 3, 4]; deleteat!(a, [1, 3]); insert!(a, 2, 9); splice!(a, 1:1, [7, 8]); Tuple(a))
t014() = (a = [1, 2, 3]; b = @view a[2:3]; b[1] = 10; push!(a, 4); (a..., b...))
t015() = (a = [5, 3, 8]; i = findfirst(==(3), a); r = filter!(x -> x > 3, a); (i, r === a, a...))
t016() = (x = 0; try; try; error("in"); finally; x += 1; error("fin"); end; catch e; (S(e.msg), x); end)
t017() = (r = Ref{Any}(); try; r[]; catch e; typeof(e); end)
t018() = (s = "héllo"; (s[1:2] |> S, nextind(s, 2), prevind(s, 4), ncodeunits(s), lastindex(s), S(s[end:-1:end]), try; s[3]; catch e; S(sprint(showerror, e)); end))
t019() = map(S, (split("a,b,,c", ","), split(" a  b "), rsplit("a.b.c", "."; limit = 2), join([1, 2, 3], ", ", " and ")) .|> string)
t020() = map(S, (replace("aXbX", "X" => "y"; count = 1), strip("  x "), lpad("7", 3, '0'), rpad("ab", 4) * "|", chop("abc"), chomp("a\n"), repeat("ab", 2), "a" * 'b' * "c", "x"^3))
