# A typed constant whose value doesn't convert (#2351): `convert`'s `InexactError`, and the name stays
# unbound.
println(1)
const b::Int = 2.5
