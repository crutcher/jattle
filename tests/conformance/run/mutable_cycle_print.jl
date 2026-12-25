# A mutable instance that holds itself (#836): it prints once more, then `#= circular reference @-d =#` in
# place of its fields, `d` how many levels up it is. Each struct's instance and each tuple is a level, and
# an immutable one is met again by `===`.
mutable struct M
    x
end
struct P
    x
end
struct Q
    a
    b
end
mutable struct N
    a
    b
end
struct E
end
m = M(1)
m.x = m
println(m)
println((m,))
println((m, m))
println(P(m))
print(m, m)
println()
println((((m,),),))
a = M(1)
b = M(a)
a.x = b
println(a)
println(b)
c = M(1)
c.x = (c, 2)
println(c)
println(c.x)
c.x = (c,)
println(c)
println(c.x)
d = M(1)
d.x = (1, M(d))
println(d)
g = M(1)
g.x = P(g)
println(g)
println(g.x)
println(P(g))
n = N(1, 2)
n.a = n
println(n)
n.b = n
println(n)
println(Q(n, n))
println(Q(1, n))
n.b = (n, (n, :s))
println(n)
e = M(1)
e.x = Q(e, E())
println(e)
println(e.x)
h = M(1)
h.x = (P(h), P(h))
println(h)
println(h.x)
k = N(1, 2)
k.a = M(k)
k.b = M(k.a)
println(k)
println(k.b)
# The same instance twice, but not inside itself, is no cycle.
s = M(1)
println((s, s))
println(Q(s, M(s)))
