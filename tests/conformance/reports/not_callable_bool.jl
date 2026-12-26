# A `Bool`, called inside a function (#1801): `Bool` is a `Number`, so rc1 hints at a missing operator.
apply_to(f, x) = f(x)
println(apply_to(x -> x + 1, 2))
apply_to(true, 1)
