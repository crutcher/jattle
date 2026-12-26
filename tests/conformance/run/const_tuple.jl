# `const a, b = v` (#2373): `v` evaluated once, its elements taken by `indexed_iterate`, and then each
# name declared constant, as 1.14 lowers it; from a literal, a tuple, a call, a global, a range; with
# `global`, in a `let` too; a name twice; and the statement's value is `v`'s.
const a, b = 1, 2
println(a + b)
const p, q = (10, (20, 30))
println(p, q)
g() = (println("g"); (7, 8))
const c, d = g()
println(c, d)
const s1, = (9, 8)
println(s1)
x0 = (5, 6, 7)
const u1, u2 = x0
println(u1, u2)
const r1, r2 = 1:2
println(r1 + r2)
global const m, k = 3, 4
println(m * k)
let
    global const n1, n2 = 5, 6
end
println(n1 + n2)
const e1, e1 = 1, 2
println(e1)
h() = a + b + c
println(h())
y = (const v1, v2 = 11, 12)
println(y, v1 + v2)
z = (const w1, w2 = g())
println(z)
