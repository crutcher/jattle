# A typed constant (#2351): `const x::T = v` converts `v` to `T`, as `convert` does, and the statement's
# value is the converted one.
const c::Int = 1
println(c)
const f::Float64 = 1
println(f)
const i::Int = 2.0
println(i, typeof(i))
x = (const d::Float64 = 3)
println(x)
const n::Number = 4
println(n, typeof(n))
const c::Int = 5
println(c)
const q::Union{Nothing, Int} = 2.0
println(q)
