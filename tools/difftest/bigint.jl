# `BigInt`'s operations, for tools/difftest/oracle.jl. Operands are `BigInt`s, signed.
OPS = Dict(
    "add" => (a, b) -> a + b,
    "sub" => (a, b) -> a - b,
    "mul" => (a, b) -> a * b,
    "neg" => a -> -a,
    "pow" => (a, e) -> a^Int(e),
    "gcd" => (a, b) -> gcd(a, b),
    "shl" => (a, k) -> a << Int(k),
    "shr" => (a, k) -> a >> Int(k),
    "div" => (a, b) -> iszero(b) ? :error : div(a, b),
    "rem" => (a, b) -> iszero(b) ? :error : rem(a, b),
    "fld" => (a, b) -> iszero(b) ? :error : fld(a, b),
    "mod" => (a, b) -> iszero(b) ? :error : mod(a, b),
    "cld" => (a, b) -> iszero(b) ? :error : cld(a, b),
    "lt" => (a, b) -> a < b,
    "eq" => (a, b) -> a == b,
)
