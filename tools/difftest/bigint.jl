# `BigInt`'s operations, for tools/difftest/oracle.jl. Operands are `BigInt`s, signed.
OPS = Dict(
    "add" => (a, b) -> a + b,
    "sub" => (a, b) -> a - b,
    "mul" => (a, b) -> a * b,
    "neg" => a -> -a,
    "div" => (a, b) -> iszero(b) ? :error : div(a, b),
    "rem" => (a, b) -> iszero(b) ? :error : rem(a, b),
    "fld" => (a, b) -> iszero(b) ? :error : fld(a, b),
    "mod" => (a, b) -> iszero(b) ? :error : mod(a, b),
    "cld" => (a, b) -> iszero(b) ? :error : cld(a, b),
    "lt" => (a, b) -> a < b,
    "eq" => (a, b) -> a == b,
)
