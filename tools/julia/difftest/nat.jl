# `Nat`'s operations, for tools/julia/difftest/oracle.jl. Operands are naturals as `BigInt`s.
# `n` kept to `p` bits under a mode (0 toward zero, 1 away from zero, 2 nearest with ties to even, 3
# nearest with ties away), as `m:e:exact` with m and e in hex: the value is `m * 2^e`, with `e` as small
# as `m < 2^p` allows. MPFR rounds for the first three; it has no ties-away mode, so that one is
# computed directly.
function round_to(n, p, mode)
    (p == 0 || mode > 3) && return :error
    if iszero(n)
        v = big(0)
    elseif mode == 3
        s = max(ndigits(n, base = 2) - Int(p), 0)
        v = s == 0 ? n : div(n + big(2)^(s - 1), big(2)^s) * big(2)^s
    else
        r = (RoundToZero, RoundFromZero, RoundNearest)[Int(mode) + 1]
        v = BigInt(BigFloat(n, r; precision = Int(p)))
    end
    e = max((iszero(v) ? 0 : ndigits(v, base = 2)) - Int(p), 0)
    string(v >> e, base = 16) * ":" * string(e, base = 16) * ":" * (v == n ? "1" : "0")
end

OPS = Dict(
    "add" => (a, b) -> a + b,
    "sub" => (a, b) -> a >= b ? a - b : :error,
    "mul" => (a, b) -> a * b,
    "mulsmall" => (a, f, t) -> a * f + t,
    "lt" => (a, b) -> a < b,
    "eq" => (a, b) -> a == b,
    "and" => (a, b) -> a & b,
    "or" => (a, b) -> a | b,
    "xor" => (a, b) -> xor(a, b),
    "andnot" => (a, b) -> a & ~b,
    "bitlen" => a -> iszero(a) ? 0 : ndigits(a, base = 2),
    "popcount" => a -> count_ones(a),
    "isqrt" => a -> isqrt(a),
    "tz" => a -> iszero(a) ? :none : trailing_zeros(a),
    "testbit" => (a, k) -> isodd(a >> Int(k)),
    "shl" => (a, k) -> a << Int(k),
    "lowbits" => (a, k) -> a & ((big(1) << Int(k)) - 1),
    "shr" => (a, k) -> a >> Int(k),
    "tof64" => a -> reinterpret(UInt64, Float64(a)),
    "todigits" => (a, b) -> 2 <= b <= 62 ? string(a, base = Int(b)) : :error,
    "fromtext" => (t, b) -> !(2 <= b <= 62) ? :error :
        something(tryparse(BigInt, iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256)))), base = Int(b)), :none),
    "fromdigits" => (d, b) -> foldl((acc, x) -> acc * b + x, reverse(digits(d, base = 256)); init = big(0)),
    "round" => round_to,
    "pow" => (a, e) -> a^Int(e),
    "gcd" => (a, b) -> gcd(a, b),
    # The Float64 nearest a / b. At 8192 bits the BigFloat quotient is exact or further from a binary64
    # tie than its own error, for the generator's sizes, so rounding it again rounds a / b once.
    "ratiof64" => (a, b) -> iszero(b) ? :error :
        reinterpret(UInt64, setprecision(() -> Float64(BigFloat(a) / BigFloat(b)), BigFloat, 8192)),
    "div" => (a, b) -> iszero(b) ? :error : div(a, b),
    "rem" => (a, b) -> iszero(b) ? :error : rem(a, b),
    "divsmall" => (a, d) -> iszero(d) ? :error : div(a, d),
    "remsmall" => (a, d) -> iszero(d) ? :error : rem(a, d),
    "setbit" => (a, k) -> a | (big(1) << Int(k)),
)
