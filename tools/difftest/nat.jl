# `Nat`'s operations, for tools/difftest/oracle.jl. Operands are naturals as `BigInt`s.
OPS = Dict(
    "add" => (a, b) -> a + b,
    "sub" => (a, b) -> a >= b ? a - b : :error,
    "mul" => (a, b) -> a * b,
    "mulsmall" => (a, f, t) -> a * f + t,
    "lt" => (a, b) -> a < b,
    "eq" => (a, b) -> a == b,
)
