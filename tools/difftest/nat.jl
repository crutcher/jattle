# `Nat`'s operations, for tools/difftest/oracle.jl. Operands are naturals as `BigInt`s.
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
    "tz" => a -> iszero(a) ? :none : trailing_zeros(a),
    "testbit" => (a, k) -> isodd(a >> Int(k)),
    "shl" => (a, k) -> a << Int(k),
    "lowbits" => (a, k) -> a & ((big(1) << Int(k)) - 1),
    "setbit" => (a, k) -> a | (big(1) << Int(k)),
)
