# Updating a field in place (#740): `a.x op= v` is `a.x = a.x op v`, the typed field converting the
# result; its value is the new value. The object is a name, read before `v`.
# compare: paths merged float
mutable struct M; x::Int; f; end
m = M(1, 2.5)
m.x += 1
println(m)
m.x *= 3
m.f -= 1
println(m)
y = (m.x -= 2)
println(y)
function bump(q)
    q.x += 10
end
println(bump(m))
println(m)
m.x += 0.0
println(m)
