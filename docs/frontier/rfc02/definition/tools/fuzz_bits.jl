# Compares the definition's operations on bits with rc1's own. Writes a file with one list of cases, each an operation, its arguments, and
# what rc1 answers; `wrong` there computes to those where the definition answers something else.
#     julia -O1 --startup-file=no tools/fuzz_bits.jl N > Fuzz.antt      (N random pairs for each operation and type)
using Random
const I = Core.Intrinsics
const N = parse(Int, get(ARGS, 1, "4")); Random.seed!(parse(Int, get(ARGS, 2, "1")))
const TYPES = Any[Bool, Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128]
unsig(::Type{Bool}) = UInt8
unsig(T) = sizeof(T) == 1 ? UInt8 : sizeof(T) == 2 ? UInt16 : sizeof(T) == 4 ? UInt32 : sizeof(T) == 8 ? UInt64 : UInt128
edge(T) = T === Bool ? [false, true] : T[0, 1, typemax(T), typemin(T), T <: Signed ? T(-1) : T(2), typemax(T) - T(1), T(7)]
draw(T) = T === Bool ? rand(Bool) : rand() < 0.4 ? rand(edge(T)) : rand() < 0.3 ? rand(T) >> rand(0:8sizeof(T)-1) : rand(T)
bitsof(x) = string(BigInt(reinterpret(unsig(typeof(x)), x)))
val(x) = x isa Tuple ? "(tuple_row ($(val(x[1])) ∷ ($(val(x[2])) ∷ [])))" : x isa Type ? "typ K.$x" : "bits K.$(typeof(x)) $(bitsof(x))"
two = [:add_int, :sub_int, :mul_int, :and_int, :or_int, :xor_int, :flipsign_int, :eq_int, :ne_int, :slt_int, :ult_int, :sle_int, :ule_int,
       :checked_sadd_int, :checked_uadd_int, :checked_ssub_int, :checked_usub_int, :checked_smul_int, :checked_umul_int]
div = [:sdiv_int, :udiv_int, :srem_int, :urem_int]
cdiv = [:checked_sdiv_int, :checked_udiv_int, :checked_srem_int, :checked_urem_int]
shifts = [:shl_int, :lshr_int, :ashr_int]
one = [:neg_int, :not_int, :ctpop_int, :ctlz_int, :cttz_int, :bswap_int]
cases = String[]
function add(name, args...)
    f = getfield(I, name)
    r = try; Base.invokelatest(f, args...); catch e; e; end
    if r isa DivideError; want = "threw (struct K.DivideError empty)"
    elseif r isa Exception; return            # not defined for these types
    else want = "got ($(val(r)))"; end
    push!(cases, "  ($name, $(join(["$(val(a))" for a in args], " ∷ ")) ∷ [], $want)")
end
for T in TYPES
    small = T === Bool
    for n in two, _ in 1:N; add(n, draw(T), draw(T)); end
    small && continue
    for n in div, _ in 1:N; b = draw(T); a = draw(T); (iszero(b) || (T <: Signed && b == -1) || reinterpret(unsig(T), b) == typemax(unsig(T))) && continue; add(n, a, b); end
    for n in cdiv, _ in 1:N; add(n, draw(T), draw(T)); end
    for n in shifts, _ in 1:N; add(n, draw(T), rand([0, 1, 7, 8, 31, 32, 63, 64, 127, 128, 200] .% UInt64)); end
end
for T in TYPES, n in one, _ in 1:N; T === Bool && n in (:bswap_int, :neg_int) && continue; sizeof(T) == 1 && n === :bswap_int && continue; add(n, draw(T)); end
for S in TYPES, T in TYPES, _ in 1:N
    sizeof(T) > sizeof(S) && (add(:zext_int, T, draw(S)); add(:sext_int, T, draw(S)))
    sizeof(T) < sizeof(S) && add(:trunc_int, T, draw(S))
end
println("""
-- Written by tools/fuzz_bits.jl: what Julia 1.14.0-rc1 answers for $(length(cases)) operations on bits.
from Prim.Native.Nat use ℕ
from std.Bool use cond
from std.List use List, [], ◌∷◌
from std.Path use refl, ◌≡◌
use julia.Known as K
from julia.Names use Intrinsic, $(join(unique([split(c, ['(', ','])[2] for c in cases]), ", "))
from julia.State use Text, Val, bits, empty, start, struct, typ
from julia.Lists use join, same
from julia.Verbs use Got, got, perform, stopped, threw
from julia.Written use written_val
from julia.Choice use ours
from julia.Calls use intrinsic
from julia.TypeRows use tuple_row
from julia.Run use booted
use julia.SumImage as Sum

abbrev written : Got Val → List ℕ
written (got v) = 0 ∷ written_val [] [] v
written (threw v) = 1 ∷ written_val [] [] v
written (stopped w) = 2 ∷ []

abbrev Case : Type 0
Case = Intrinsic × List Val × Got Val

abbrev ours_says : Case → Got Val
ours_says c = (perform (start 0) (intrinsic c.0 ours c.1) (booted Sum.image Sum.callee [])).0

abbrev wrong_among : List Case → List (Case × Got Val)
wrong_among [] = []
wrong_among (c ∷ cs) = cond (same (written (ours_says c)) (written c.2)) (wrong_among cs) ((c, ours_says c) ∷ wrong_among cs)
""")
const CHUNK = 400
names = String[]
for (k, i) in enumerate(1:CHUNK:length(cases))
    push!(names, "cases$k")
    println("abbrev cases$k : List Case\ncases$k = [\n", join(cases[i:min(end, i+CHUNK-1)], ",\n"), "\n]\n")
    println("-- all as rc1 says\nright$k : wrong_among cases$k ≡ []\nright$k = refl\n")
end
println(stderr, length(cases), " cases in ", length(names), " lists")
