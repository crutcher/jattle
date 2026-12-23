# The converting constructor converts each typed field in order (#740): `Int64(2.5)` is an
# `InexactError`.
struct P
    x::Int
end
println(P(2.0))
P(2.5)
