# As fuzz_bits.jl, for operations on floats. NaNs are compared as one, since their bits differ between processors.
#     julia -O1 --startup-file=no tools/fuzz_floats.jl N SEED > Fuzz.antt
using Random
const I = Core.Intrinsics
const N = parse(Int, get(ARGS, 1, "4")); Random.seed!(parse(Int, get(ARGS, 2, "1")))
const FLOATS = Any[Float16, Float32, Float64]
const INTS = Any[Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64]
unsig(T) = sizeof(T) == 1 ? UInt8 : sizeof(T) == 2 ? UInt16 : sizeof(T) == 4 ? UInt32 : UInt64
edge(T) = T[0, -0.0, 1, -1, 0.5, 1.5, 2.5, -2.5, 3, 0.1, Inf, -Inf, NaN, floatmax(T), -floatmax(T), floatmin(T), nextfloat(zero(T)), prevfloat(zero(T)), eps(T), prevfloat(one(T)), maxintfloat(T), 1e4]
draw(T) = (r = rand(); r < 0.35 ? rand(edge(T)) : r < 0.6 ? reinterpret(T, rand(unsig(T))) : r < 0.8 ? T((rand() - 0.5) * 1000) : T(rand(-200:200)) / T(rand(1:20)))
drawi(T) = (r = rand(); r < 0.3 ? rand(T[0, 1, typemax(T), typemin(T), typemax(T) - T(1)]) : r < 0.6 ? rand(T) >> rand(0:8sizeof(T)-1) : rand(T))
canon(x) = x isa AbstractFloat && isnan(x) ? typeof(x)(NaN) : x
val(x) = x isa Type ? "typ K.$x" : "bits K.$(typeof(x)) $(x isa Bool ? Int(x) : string(BigInt(reinterpret(unsig(typeof(x)), canon(x)))))"
cases = String[]
# through compiled code: `muladd` and conversions differ in rc1's own interpreter
const COMPILED = Dict{Any,Any}()
call(f, args...) = Base.invokelatest(get!(() -> Core.eval(Main, :((xs...) -> $f(xs...))), COMPILED, f), args...)
function add(name, args...)
    r = call(getfield(I, name), args...)
    push!(cases, "  ($name, $(join([val(a) for a in args], " ∷ ")) ∷ [], $(val(r)))")
end
for T in FLOATS
    for n in [:add_float, :sub_float, :mul_float, :div_float, :min_float, :max_float, :copysign_float, :eq_float, :ne_float, :lt_float, :le_float, :fpiseq], _ in 1:N; add(n, draw(T), draw(T)); end
    for n in [:neg_float, :abs_float, :ceil_llvm, :floor_llvm, :trunc_llvm, :rint_llvm, :sqrt_llvm], _ in 1:N; add(n, draw(T)); end
    for _ in 1:3N; add(:fma_float, draw(T), draw(T), draw(T)); end
    for S in INTS, _ in 1:N; add(S <: Signed ? :sitofp : :uitofp, T, drawi(S)); end
    for S in INTS, _ in 1:N; x = draw(T); (isfinite(x) && typemin(S) <= trunc(x) <= typemax(S)) || continue; add(S <: Signed ? :fptosi : :fptoui, S, x); end
    for S in FLOATS, _ in 1:2N; sizeof(S) < sizeof(T) && add(:fptrunc, S, draw(T)); sizeof(S) > sizeof(T) && add(:fpext, S, draw(T)); end
end
println("""
-- Written by tools/fuzz_floats.jl: what Julia 1.14.0-rc1 answers for $(length(cases)) operations on floats.
from Prim.Native.Nat use ℕ
from std.Bool use cond
from std.List use List, [], ◌∷◌
from std.Path use refl, ◌≡◌
use julia.Known as K
from julia.Names use Intrinsic, $(join(sort(unique([split(c, ['(', ','])[2] for c in cases])), ", "))
from julia.State use Val, bits, start, typ
from julia.Lists use same
from julia.Verbs use Got, got, perform, stopped, threw
from julia.Written use written_val
from julia.Choice use ours
from julia.Calls use intrinsic
from julia.Floats use Size, back, float, size_of
from RattleIeee.Float use canonicalize
from std.Option use none, some
from julia.Run use booted
use julia.SumImage as Sum

-- a NaN is a NaN
abbrev plain : Val → Val
plain (bits t n) = elim (size_of t) [ some z ↦ bits t (back z (canonicalize (float z n))) | none ↦ bits t n ]
plain v = v

abbrev written : Got Val → List ℕ
written (got v) = 0 ∷ written_val [] [] (plain v)
written (threw v) = 1 ∷ []
written (stopped w) = 2 ∷ []

abbrev Case : Type 0
Case = Intrinsic × List Val × Val

abbrev ours_says : Case → Got Val
ours_says c = (perform (start 0) (intrinsic c.0 ours c.1) (booted Sum.image Sum.callee [])).0

abbrev wrong_among : List Case → List (Case × Got Val)
wrong_among [] = []
wrong_among (c ∷ cs) = cond (same (written (ours_says c)) (written (got c.2))) (wrong_among cs) ((c, ours_says c) ∷ wrong_among cs)
""")
const CHUNK = 400
for (k, i) in enumerate(1:CHUNK:length(cases))
    println("abbrev cases$k : List Case\ncases$k = [\n", join(cases[i:min(end, i+CHUNK-1)], ",\n"), "\n]\n")
    println("-- all as rc1 says\nright$k : wrong_among cases$k ≡ []\nright$k = refl\n")
end
println(stderr, length(cases), " cases")
