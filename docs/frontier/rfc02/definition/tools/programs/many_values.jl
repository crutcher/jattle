# Small programs about numbers, collections and types.
S(x) = Symbol(x)
struct P{T}; x::T; y::T; end
struct Q; a::Int; b::Union{Int, Nothing}; end
mutable struct M; n::Int; const c::Int; s::Any; M(n) = new(n, 2 * n); end
abstract type Shape end
struct Sq <: Shape; s::Float64; end
struct Ci <: Shape; r::Float64; end
area(s::Sq) = s.s^2
area(c::Ci) = 3.0 * c.r^2
area(::Shape) = 0.0
Base.:+(a::P, b::P) = P(a.x + b.x, a.y + b.y)
t001() = area(Sq(2.0)), area(Ci(1.0))
t002() = P(1, 2) + P(3, 4)
t003() = P(1, 2.0)
t004() = P{Float64}(1, 2)
t005() = Q(1, nothing), Q(1, 2)
t006() = Q(1, "a")
t007() = (m = M(3); m.n = 5; (m.n, m.c, isdefined(m, :s)))
t008() = (m = M(3); m.c = 5)
t009() = M(3).s
t010() = (m = M(3); m.zz)
t011() = [1, 2, 3] .+ 1 == [2, 3, 4]
t012() = sum([1, 2, 3]), prod([1, 2, 3, 4]), maximum([3, 9, 2]), minimum([3, 9, 2])
t013() = sum(x -> x^2, 1:4)
t014() = reduce(+, [1, 2, 3]; init = 10)
t015() = foldl(-, [10, 2, 3]), foldr(-, [10, 2, 3])
t016() = mapreduce(abs, max, [-3, 2])
t017() = (a = [3, 1, 2]; sort!(a); (a[1], a[2], a[3]))
t018() = sort(["b", "a", "c"])[1] == "a"
t019() = sort([3, 1, 2], by = x -> -x)[1]
t020() = sortperm([3, 1, 2]) == [2, 3, 1]
t021() = issorted([1, 2, 3]), issorted([2, 1])
t022() = reverse([1, 2, 3]) == [3, 2, 1]
t023() = [1, 2] == [1, 2], [1, 2] == [1, 3], [1, 2] === [1, 2]
t024() = vcat([1], [2, 3]) == [1, 2, 3]
t025() = append!([1], [2, 3])[3]
t026() = (a = [1, 2, 3]; (pop!(a), popfirst!(a), length(a)))
t027() = (a = [1, 2, 3]; insert!(a, 2, 9); a == [1, 9, 2, 3])
t028() = (a = [1, 2, 3]; deleteat!(a, 2); a == [1, 3])
t029() = pop!(Int[])
t030() = filter(isodd, [1, 2, 3]) == [1, 3]
t031() = findall(isodd, [1, 2, 3]) == [1, 3]
t032() = findfirst(==(2), [1, 2, 3]), findfirst(==(7), [1, 2, 3])
t033() = any(isodd, [2, 4]), all(iseven, [2, 4]), 3 in [1, 2, 3], 4 in (1, 2)
t034() = collect(1:3) == [1, 2, 3]
t035() = length(1:2:10), last(1:2:10), step(1:2:10)
t036() = (1:10)[3], (1:10)[2:4]
t037() = (1:3)[4]
t038() = zeros(3) == [0.0, 0.0, 0.0], ones(Int, 2) == [1, 1], fill(7, 2) == [7, 7]
t039() = [i + j for i in 1:2, j in 1:3][2, 3]
t040() = size([1 2; 3 4]), [1 2; 3 4][2, 1]
t041() = [1 2; 3 4] * [1, 1] == [3, 7]
t042() = [1 2; 3 4]' == [1 3; 2 4]
t043() = (d = Dict("a" => 1); d["b"] = 2; (haskey(d, "a"), haskey(d, "z"), get(d, "z", 9), length(d)))
t044() = Dict(:a => 1)[:b]
t045() = (d = Dict(1 => 2, 3 => 4); delete!(d, 1); (length(d), sum(values(d))))
t046() = sort(collect(keys(Dict(3 => 1, 1 => 1, 2 => 1)))) == [1, 2, 3]
t047() = (d = Dict{Symbol, Int}(); for s in (:c, :a, :b); d[s] = 1; end; Tuple(keys(d)))
t048() = (s = Set([1, 2, 2]); (length(s), 2 in s, 5 in s))
t049() = length(union(Set([1]), Set([2]))), length(intersect([1, 2], [2, 3]))
t050() = unique([1, 2, 1]) == [1, 2]
t051() = zip([1, 2], [3, 4]) |> collect == [(1, 3), (2, 4)]
t052() = (r = 0; for (i, x) in enumerate([5, 6]); r += i * x; end; r)
t053() = first([4, 5]), last([4, 5]), first(Int[]) 
t054() = typemax(Int), typemin(Int8), typemax(UInt16)
t055() = typemax(Int) + 1
t056() = Base.checked_add(typemax(Int), 1)
t057() = Int8(300)
t058() = Int(2.5)
t059() = Int(3.0), round(Int, 2.5), round(Int, 3.5), floor(Int, -1.5), ceil(Int, 1.2), trunc(Int, -1.7)
t060() = round(3.14159, digits = 2)
t061() = 1 // 3 + 1 // 6
t062() = 1 // 0
t063() = 0 // 0
t064() = (1 + 2im) * (3 - 1im), abs(3 + 4im)
t065() = div(7, 2), rem(-7, 2), mod(-7, 2), fld(-7, 2), cld(7, 2), divrem(7, 2)
t066() = 2^62, 2^63, 2^-1
t067() = 2.0^0.5, exp(0.0), log(1.0)
t068() = exp(1.0), log(10.0), sin(1.0), cos(1.0), tan(1.0)
t069() = sqrt(16.0), cbrt(27.0), hypot(3.0, 4.0)
t070() = 5 & 3, 5 | 3, xor(5, 3), ~5, 1 << 4, -16 >> 2, -16 >>> 60
t071() = count_ones(7), leading_zeros(1), trailing_zeros(8)
t072() = 1 < 2.0, 1 == 1.0, 1 === 1.0, isequal(NaN, NaN), NaN == NaN
t073() = min(1, 2.0), max(NaN, 1.0), clamp(5, 1, 3)
t074() = isnan(NaN), isinf(-Inf), isfinite(1.0), signbit(-0.0)
t075() = big(2)^10 == 1024
t076() = promote(1, 2.0), promote_type(Int, Float32)
t077() = convert(Int, 3.0), convert(Float32, 1), Float16(1.5)
t078() = convert(Int, 3.5)
t079() = reinterpret(UInt64, 1.0), reinterpret(Float32, 0x3f800000)
t080() = Int32(5) + Int64(3) isa Int64, UInt8(3) * UInt8(100)
t081() = typeof((1, 'a')), typeof(P(1, 2)), Vector{Int} <: AbstractVector, Int <: Real
t082() = supertype(Int), eltype([1.0]), eltype(1:3)
t083() = isa(1, Union{Int, String}), nameof(P), fieldnames(Q)
t084() = P(1, 2) === P(1, 2), P(1, 2) == P(1, 2)
t085() = (1, 2, 3)[2:3], (1, 2)..., length((1, 2))
t086() = (1, 2)[3]
t087() = (a = 1, b = 2)[:b], merge((a = 1,), (b = 2,)), keys((a = 1,))
t088() = (a = 1,).c
t089() = ntuple(i -> i^2, 3)
t090() = map(+, [1, 2], [3, 4]) == [4, 6]
t091() = something(nothing, 3), isnothing(nothing), ismissing(missing), coalesce(missing, 2)
t092() = missing + 1, missing == missing
t093() = copy([1, 2])[2], (a = [1]; b = a; push!(b, 2); length(a))
t094() = (a = [[1]]; b = deepcopy(a); push!(b[1], 2); (length(a[1]), length(b[1])))
t095() = view([1, 2, 3], 2:3)[1], sum(view([1, 2, 3], 2:3))
t096() = reshape(1:6, 2, 3)[2, 3], vec([1 2; 3 4]) == [1, 3, 2, 4]
t097() = hcat([1, 2], [3, 4]) == [1 3; 2 4]
t098() = accumulate(+, [1, 2, 3]) == [1, 3, 6], cumsum([1, 2, 3]) == [1, 3, 6], diff([1, 4, 9]) == [3, 5]
t099() = argmax([1, 9, 3]), findmax([1, 9, 3]), extrema([3, 1, 2])
t100() = isprime_(7), isprime_(9)
isprime_(n) = all(i -> n % i != 0, 2:isqrt(n))
