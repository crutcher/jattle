# `BigInt`'s operations, for tools/difftest/oracle.jl. Operands are `BigInt`s, signed.
OPS = Dict(
    "add" => (a, b) -> a + b,
    "sub" => (a, b) -> a - b,
    "mul" => (a, b) -> a * b,
    "neg" => a -> -a,
    "lt" => (a, b) -> a < b,
    "eq" => (a, b) -> a == b,
)
