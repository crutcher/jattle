# `BigFloat`'s operations, for tools/difftest/oracle.jl. Operands are `BigInt`s: an integer, a
# precision, and a mode (0 Nearest, 1 ToZero, 2 FromZero, 3 Up, 4 Down).
const MODES = [RoundNearest, RoundToZero, RoundFromZero, RoundUp, RoundDown]

# A BigFloat as the driver writes it: `nan`, `inf`, `-inf`, `0`, `-0`, or `[-]M:E` for ± 0.M × 2^E.
function show_float(x::BigFloat)
    isnan(x) && return :nan
    isinf(x) && return Symbol(x > 0 ? "inf" : "-inf")
    iszero(x) && return Symbol(signbit(x) ? "-0" : "0")
    p = precision(x)
    e = exponent(x) + 1
    m = setprecision(BigFloat, p + 64) do
        BigInt(ldexp(abs(x), p - e))
    end
    Symbol((signbit(x) ? "-" : "") * string(m, base = 16) * ":" * string(e))
end

# `f` of the operands under precision `p` and mode `m`, as Julia's operators round.
under(f, p, m) = setprecision(() -> setrounding(f, BigFloat, MODES[Int(m) + 1]), BigFloat, Int(p))

# `a × 2^k` at precision `p`: `a` to nearest, then scaled (exactly, unless it leaves MPFR's range).
scaled(a, p, k) = under(() -> ldexp(BigFloat(a; precision = Int(p)), Int(k)), p, 0)

# `op` of two scaled operands, `a × 2^ka` and `b × 2^kb`.
two(op) = (a, pa, ka, b, pb, kb, p, m) -> (pa < 1 || pb < 1 || p < 1) ? :error : begin
    x = scaled(a, pa, ka)
    y = scaled(b, pb, kb)
    show_float(under(() -> op(x, y), p, m))
end

OPS = Dict(
    "add" => two(+),
    "sub" => two(-),
    "div" => two(/),
    "tof64" => (a, pa, k, m) -> pa < 1 ? :error : begin
        y = Float64(scaled(a, pa, k), MODES[Int(m) + 1])
        isnan(y) ? :nan : Symbol(string(reinterpret(UInt64, y), base = 16))
    end,
    # The text is the number's bytes, the most significant first. `nothing` is `invalid`; Julia throws
    # for a 0 byte, which is `nul`.
    "parse" => (t, p, m) -> p < 1 ? :error : begin
        text = iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256))))
        try
            r = tryparse(BigFloat, text; precision = Int(p), rounding = convert(Base.MPFR.MPFRRoundingMode, MODES[Int(m) + 1]))
            r === nothing ? :invalid : show_float(r)
        catch e
            e isa ArgumentError ? :nul : rethrow()
        end
    end,
    "dec" => (a, e, p, m) -> p < 1 ? :error :
        show_float(parse(BigFloat, string(a) * "e" * string(e); precision = Int(p), rounding = convert(Base.MPFR.MPFRRoundingMode, MODES[Int(m) + 1]))),
    "fromf64" => (w, p, m) -> p < 1 ? :error : show_float(BigFloat(reinterpret(Float64, UInt64(w)), MODES[Int(m) + 1]; precision = Int(p))),
    "fma" => (a, pa, ka, b, pb, kb, c, pc, kc, p, m) -> (pa < 1 || pb < 1 || pc < 1 || p < 1) ? :error : begin
        x, y, z = scaled(a, pa, ka), scaled(b, pb, kb), scaled(c, pc, kc)
        show_float(under(() -> fma(x, y, z), p, m))
    end,
    # Julia's sqrt throws a DomainError below zero, where MPFR (and the crate) give NaN.
    "sqrt" => (a, pa, k, p, m) -> (pa < 1 || p < 1) ? :error : begin
        x = scaled(a, pa, k)
        try
            show_float(under(() -> sqrt(x), p, m))
        catch e
            e isa DomainError ? :domain : rethrow()
        end
    end,
    "ldexp" => (a, pa, k, p, m) -> (pa < 1 || p < 1) ? :error : begin
        x = BigFloat(a; precision = Int(pa))
        show_float(under(() -> ldexp(x, Int(k)), p, m))
    end,
    "mul" => (a, pa, b, pb, p, m) -> (pa < 1 || pb < 1 || p < 1) ? :error : begin
        x = BigFloat(a; precision = Int(pa))
        y = BigFloat(b; precision = Int(pb))
        show_float(under(() -> x * y, p, m))
    end,
    "frombig" => (a, p, m) -> p < 1 ? :error : show_float(BigFloat(a, MODES[Int(m) + 1]; precision = Int(p))),
)
